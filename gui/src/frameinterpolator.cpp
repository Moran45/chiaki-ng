// SPDX-License-Identifier: LicenseRef-AGPL-3.0-only-OpenSSL

#include "frameinterpolator.h"
#ifdef CHIAKI_HAVE_AMF_FRC
#include "amffrc.h"
#else
class AmfFrc {};
#endif

#include <chiaki/time.h>

#include <QLoggingCategory>

#include <algorithm>
#include <chrono>

extern "C" {
#include <libavutil/frame.h>
#include <libavutil/hwcontext.h>
}

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#ifndef CREATE_WAITABLE_TIMER_HIGH_RESOLUTION
#define CREATE_WAITABLE_TIMER_HIGH_RESOLUTION 0x00000002
#endif
#endif

Q_DECLARE_LOGGING_CATEGORY(chiakiGui)

// Separación entre dos cuadros del stream que todavía se considera «30 fps seguidos»
static constexpr double MIN_GAP_S = 0.024;
static constexpr double MAX_GAP_S = 0.055;
// Cuánto se recupera por cuadro el retraso acumulado tras una llegada tardía
static constexpr int64_t CATCH_UP_US = 300;
// Colchón para que una variación normal al generar no retrase la salida
static constexpr int64_t MARGIN_US = 2000;
static constexpr int64_t STATS_INTERVAL_US = 30 * 1000000;

static int64_t NowUs()
{
	return static_cast<int64_t>(chiaki_time_now_monotonic_us());
}

bool FrameInterpolator::Available()
{
#ifdef CHIAKI_HAVE_AMF_FRC
	return AmfFrc::RuntimePresent();
#else
	return false;
#endif
}

FrameInterpolator::FrameInterpolator(Deliver deliver)
	: deliver(std::move(deliver))
{
#ifdef _WIN32
	// Los temporizadores normales de Windows pueden desviarse hasta 15 ms, casi un cuadro entero
	timer = CreateWaitableTimerExW(nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
#endif
	thread = std::thread(&FrameInterpolator::Run, this);
}

FrameInterpolator::~FrameInterpolator()
{
	{
		std::lock_guard<std::mutex> lock(mutex);
		stopping = true;
	}
	condition.notify_all();
	thread.join();
	for(Item &item : queue)
		av_frame_free(&item.frame.frame);
#ifdef _WIN32
	if(timer)
		CloseHandle(timer);
#endif
}

AVFrame *FrameInterpolator::Generate(const AVFrame *frame)
{
#ifdef CHIAKI_HAVE_AMF_FRC
	AVFrame *sw = nullptr;
	const AVFrame *source = frame;
	if(frame->hw_frames_ctx)
	{
		sw = av_frame_alloc();
		if(!sw || av_hwframe_transfer_data(sw, frame, 0) < 0)
		{
			av_frame_free(&sw);
			failed = true;
			qCWarning(chiakiGui) << "[framegen] no se pudo leer el cuadro decodificado; generación apagada en esta sesión";
			return nullptr;
		}
		source = sw;
	}

	if(source->format != AV_PIX_FMT_NV12 && source->format != AV_PIX_FMT_P010LE)
	{
		failed = true;
		qCWarning(chiakiGui) << "[framegen] formato de video no compatible:" << source->format;
		av_frame_free(&sw);
		return nullptr;
	}

	if(!frc || source->width != frc_width || source->height != frc_height || source->format != frc_format)
	{
		frc = std::make_unique<AmfFrc>();
		if(!frc->Init(source->width, source->height, source->format == AV_PIX_FMT_P010LE))
		{
			failed = true;
			qCWarning(chiakiGui) << "[framegen] esta GPU no puede generar cuadros:" << frc->Error().c_str();
			frc.reset();
			av_frame_free(&sw);
			return nullptr;
		}
		frc_width = source->width;
		frc_height = source->height;
		frc_format = source->format;
		qCInfo(chiakiGui).nospace() << "[framegen] generando cuadros de " << frc_width << "x" << frc_height
			<< (source->format == AV_PIX_FMT_P010LE ? " a 10 bits" : " a 8 bits");
	}

	AVFrame *out = av_frame_alloc();
	if(out)
	{
		out->format = source->format;
		out->width = source->width;
		out->height = source->height;
		if(av_frame_get_buffer(out, 0) < 0)
			av_frame_free(&out);
	}
	if(!out)
	{
		av_frame_free(&sw);
		return nullptr;
	}

	const uint8_t *const src[2] = { source->data[0], source->data[1] };
	const AmfFrc::Result result = frc->Process(src, source->linesize, out->data, out->linesize);
	if(result == AmfFrc::Result::Ok)
	{
		// Mismos colores y metadatos HDR que el original
		av_frame_copy_props(out, frame);
		out->decode_error_flags = 0;
	}
	else
	{
		av_frame_free(&out);
		if(result == AmfFrc::Result::Error)
		{
			failed = true;
			qCWarning(chiakiGui) << "[framegen] falló la generación; apagada en esta sesión:" << frc->Error().c_str();
		}
	}
	av_frame_free(&sw);
	return out;
#else
	(void)frame;
	return nullptr;
#endif
}

void FrameInterpolator::Submit(ChiakiFfmpegFrame frame, int32_t frames_lost)
{
	if(!frame.frame)
		return;
	const double gap_s = last_pts >= 0.0 ? frame.pts - last_pts : -1.0;
	last_pts = frame.pts;

	AVFrame *generated = nullptr;
	if(enabled && !failed)
	{
		const bool continuous = gap_s > MIN_GAP_S && gap_s < MAX_GAP_S && frames_lost == 0 && !frame.recovered;
#ifdef CHIAKI_HAVE_AMF_FRC
		// No mezclar dos cuadros que no van seguidos, ni un stream que ya viene a 60
		if(!continuous && frc)
			frc->Reset();
#endif
		if(gap_s < 0.0 || gap_s > MIN_GAP_S)
		{
			const int64_t begin_us = NowUs();
			generated = Generate(frame.frame);
			const int64_t took_us = NowUs() - begin_us;
			if(generated)
			{
				generate_sum_us += took_us;
				generate_max_us = std::max(generate_max_us, took_us);
			}
		}
	}
#ifdef CHIAKI_HAVE_AMF_FRC
	else if(frc)
		frc->Reset();
#endif

	const int64_t now_us = NowUs();
	if(!generated)
	{
		stats_passed++;
		next_due_us = 0;
		Enqueue(frame, frames_lost, now_us);
		LogStats(now_us);
		return;
	}

	const int64_t half_us = static_cast<int64_t>(gap_s * 500000.0);
	const int64_t slack_us = next_due_us - now_us;
	if(next_due_us == 0 || slack_us < 0 || slack_us > half_us)
	{
		if(next_due_us != 0)
			stats_resync++;
		next_due_us = now_us + MARGIN_US;
	}
	else if(slack_us > MARGIN_US)
		next_due_us -= std::min(slack_us - MARGIN_US, CATCH_UP_US);

	ChiakiFfmpegFrame middle = {};
	middle.frame = generated;
	middle.pts = frame.pts - gap_s / 2.0;
	middle.duration = gap_s / 2.0;
	frame.duration = gap_s / 2.0;
	Enqueue(middle, 0, next_due_us);
	Enqueue(frame, frames_lost, next_due_us + half_us);
	next_due_us += 2 * half_us;
	stats_generated++;
	LogStats(now_us);
}

void FrameInterpolator::LogStats(int64_t now_us)
{
	if(stats_since_us == 0)
		stats_since_us = now_us;
	if(now_us - stats_since_us < STATS_INTERVAL_US)
		return;
	qCInfo(chiakiGui).nospace() << "[framegen] en " << (now_us - stats_since_us) / 1000000 << " s: "
		<< stats_generated << " generados, " << stats_passed << " sin generar, " << stats_resync << " reajustes; "
		<< (stats_generated ? generate_sum_us / stats_generated / 1000.0 : 0.0) << " ms por cuadro (máx "
		<< generate_max_us / 1000.0 << ")";
	stats_since_us = now_us;
	generate_sum_us = 0;
	generate_max_us = 0;
	stats_generated = 0;
	stats_passed = 0;
	stats_resync = 0;
}

void FrameInterpolator::Enqueue(ChiakiFfmpegFrame frame, int32_t frames_lost, int64_t due_us)
{
	{
		std::lock_guard<std::mutex> lock(mutex);
		// Nada puede salir después que el cuadro siguiente: si este va antes, los pendientes se adelantan
		for(Item &item : queue)
			item.due_us = std::min(item.due_us, due_us);
		queue.push_back({ frame, frames_lost, due_us });
	}
	condition.notify_all();
}

void FrameInterpolator::Run()
{
#ifdef _WIN32
	SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
#endif
	std::unique_lock<std::mutex> lock(mutex);
	while(!stopping)
	{
		if(queue.empty())
		{
			condition.wait(lock);
			continue;
		}
		const int64_t wait_us = queue.front().due_us - NowUs();
		if(wait_us > 0)
		{
#ifdef _WIN32
			if(timer)
			{
				// En tramos cortos, por si al llegar otro cuadro el pendiente se adelanta
				LARGE_INTEGER due;
				due.QuadPart = -10 * std::min<int64_t>(wait_us, 2000);
				lock.unlock();
				if(SetWaitableTimer(timer, &due, 0, nullptr, nullptr, FALSE))
					WaitForSingleObject(timer, 20);
				else
					Sleep(1);
				lock.lock();
				continue;
			}
#endif
			condition.wait_for(lock, std::chrono::microseconds(wait_us));
			continue;
		}
		Item item = queue.front();
		queue.pop_front();
		lock.unlock();
		deliver(item.frame, item.frames_lost);
		lock.lock();
	}
}
