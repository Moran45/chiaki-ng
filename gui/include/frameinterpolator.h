// SPDX-License-Identifier: LicenseRef-AGPL-3.0-only-OpenSSL

#ifndef CHIAKI_FRAMEINTERPOLATOR_H
#define CHIAKI_FRAMEINTERPOLATOR_H

#include <chiaki/ffmpegdecoder.h>

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>

class AmfFrc;

/**
 * Rediseño handheld: convierte un stream de 30 fps en 60. Entre cada par de cuadros intercala uno
 * generado por la GPU y los entrega a ritmo parejo: el generado en cuanto está listo y el original
 * medio intervalo después (~17 ms de retraso más lo que tarde en generarse, ~8 ms en la Ally).
 *
 * Submit() se llama siempre desde el mismo hilo (el de los cuadros); deliver corre en un hilo propio.
 */
class FrameInterpolator
{
	public:
		using Deliver = std::function<void(ChiakiFfmpegFrame frame, int32_t frames_lost)>;

		/// true si esta compilación y el driver instalado pueden generar cuadros.
		static bool Available();

		explicit FrameInterpolator(Deliver deliver);
		~FrameInterpolator();
		FrameInterpolator(const FrameInterpolator &) = delete;
		FrameInterpolator &operator=(const FrameInterpolator &) = delete;

		/// Se puede cambiar en pleno juego: apagado, los cuadros pasan tal cual.
		void SetEnabled(bool enabled) { this->enabled = enabled; }
		/// Toma posesión de frame.frame.
		void Submit(ChiakiFfmpegFrame frame, int32_t frames_lost);

	private:
		struct Item
		{
			ChiakiFfmpegFrame frame;
			int32_t frames_lost;
			int64_t due_us;
		};

		AVFrame *Generate(const AVFrame *frame);
		void Enqueue(ChiakiFfmpegFrame frame, int32_t frames_lost, int64_t due_us);
		void Run();
		void LogStats(int64_t now_us);

		Deliver deliver;
		std::atomic<bool> enabled{true};

		std::unique_ptr<AmfFrc> frc;
		int frc_width = 0;
		int frc_height = 0;
		int frc_format = -1;
		bool failed = false;
		double last_pts = -1.0;

		// Línea de tiempo de salida, en microsegundos del reloj monótono
		int64_t next_due_us = 0;

		int64_t stats_since_us = 0;
		int64_t generate_sum_us = 0;
		int64_t generate_max_us = 0;
		int stats_generated = 0;
		int stats_passed = 0;
		int stats_resync = 0;

		std::mutex mutex;
		std::condition_variable condition;
		std::deque<Item> queue;
		bool stopping = false;
		void *timer = nullptr;
		std::thread thread;
};

#endif // CHIAKI_FRAMEINTERPOLATOR_H
