// SPDX-License-Identifier: LicenseRef-AGPL-3.0-only-OpenSSL

#include "amffrc.h"

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <algorithm>
#include <cstring>

#include <AMF/core/Factory.h>
#include <AMF/components/Component.h>
#include <AMF/components/FRC.h>

struct AmfFrc::Private
{
	amf::AMFContextPtr context;
	amf::AMFComponentPtr frc;
	amf::AMF_SURFACE_FORMAT format = amf::AMF_SURFACE_NV12;
	int width = 0;
	int height = 0;
	int row_bytes = 0;
	int64_t frame_index = 0;
	bool have_previous = false;
};

// Se queda cargada: la app puede crear varias sesiones y AMF no soporta bien descargarse y recargarse.
static HMODULE AmfModule()
{
	static HMODULE module = LoadLibraryW(AMF_DLL_NAME);
	return module;
}

static amf::AMFFactory *AmfFactory(std::string &error)
{
	static amf::AMFFactory *factory = nullptr;
	if(factory)
		return factory;
	HMODULE module = AmfModule();
	if(!module)
	{
		error = "el driver no trae AMF";
		return nullptr;
	}
	auto query_version = reinterpret_cast<AMFQueryVersion_Fn>(reinterpret_cast<void *>(GetProcAddress(module, AMF_QUERY_VERSION_FUNCTION_NAME)));
	auto init = reinterpret_cast<AMFInit_Fn>(reinterpret_cast<void *>(GetProcAddress(module, AMF_INIT_FUNCTION_NAME)));
	amf_uint64 version = 0;
	if(!query_version || !init || query_version(&version) != AMF_OK)
	{
		error = "AMF no responde";
		return nullptr;
	}
	// Pedir una versión más nueva que la del driver hace fallar AMFInit
	const AMF_RESULT r = init(std::min<amf_uint64>(version, AMF_FULL_VERSION), &factory);
	if(r != AMF_OK)
	{
		factory = nullptr;
		error = "AMFInit falló: " + std::to_string(static_cast<int>(r));
	}
	return factory;
}

static void CopyPlane(uint8_t *dst, int dst_stride, const uint8_t *src, int src_stride, int row_bytes, int rows)
{
	for(int y = 0; y < rows; y++)
		memcpy(dst + static_cast<ptrdiff_t>(y) * dst_stride, src + static_cast<ptrdiff_t>(y) * src_stride, row_bytes);
}

AmfFrc::AmfFrc() = default;

AmfFrc::~AmfFrc()
{
	if(!d)
		return;
	if(d->frc)
		d->frc->Terminate();
	d->frc = nullptr;
	if(d->context)
		d->context->Terminate();
}

bool AmfFrc::RuntimePresent()
{
	return AmfModule() != nullptr;
}

bool AmfFrc::Init(int width, int height, bool ten_bit)
{
	amf::AMFFactory *factory = AmfFactory(error);
	if(!factory)
		return false;

	auto p = std::make_unique<Private>();
	auto fail = [this](const char *step, AMF_RESULT r) {
		error = std::string(step) + ": " + std::to_string(static_cast<int>(r));
		return false;
	};
	AMF_RESULT r = factory->CreateContext(&p->context);
	if(r != AMF_OK)
		return fail("CreateContext", r);
	r = p->context->InitDX11(nullptr);
	if(r != AMF_OK)
		return fail("InitDX11", r);
	r = factory->CreateComponent(p->context, AMFFRC, &p->frc);
	if(r != AMF_OK)
		return fail("CreateComponent", r);

	// Solo el cuadro intermedio (el original sigue su camino normal), con búsqueda reducida para GPU
	// integradas y sin esperar un cuadro más, que sumaría 33 ms de retraso.
	const AMF_RESULT props[] = {
		p->frc->SetProperty(AMF_FRC_ENGINE_TYPE, static_cast<amf_int64>(FRC_ENGINE_DX11)),
		p->frc->SetProperty(AMF_FRC_MODE, static_cast<amf_int64>(FRC_ONLY_INTERPOLATED)),
		p->frc->SetProperty(AMF_FRC_ENABLE_FALLBACK, true),
		p->frc->SetProperty(AMF_FRC_INDICATOR, false),
		p->frc->SetProperty(AMF_FRC_PROFILE, static_cast<amf_int64>(FRC_PROFILE_HIGH)),
		p->frc->SetProperty(AMF_FRC_MV_SEARCH_MODE, static_cast<amf_int64>(FRC_MV_SEARCH_PERFORMANCE)),
		p->frc->SetProperty(AMF_FRC_USE_FUTURE_FRAME, false)
	};
	for(AMF_RESULT prop : props)
		if(prop != AMF_OK)
			return fail("SetProperty", prop);

	p->format = ten_bit ? amf::AMF_SURFACE_P010 : amf::AMF_SURFACE_NV12;
	p->width = width;
	p->height = height;
	p->row_bytes = width * (ten_bit ? 2 : 1);
	r = p->frc->Init(p->format, width, height);
	if(r != AMF_OK)
		return fail("Init", r);

	d = std::move(p);
	error.clear();
	return true;
}

void AmfFrc::Reset()
{
	if(d)
		d->have_previous = false;
}

AmfFrc::Result AmfFrc::Process(const uint8_t *const src[2], const int src_stride[2],
		uint8_t *const dst[2], const int dst_stride[2])
{
	if(!d)
		return Result::Error;
	auto fail = [this](const char *step, AMF_RESULT r) {
		error = std::string(step) + ": " + std::to_string(static_cast<int>(r));
		d->have_previous = false;
		return Result::Error;
	};

	amf::AMFSurfacePtr input;
	AMF_RESULT r = d->context->AllocSurface(amf::AMF_MEMORY_HOST, d->format, d->width, d->height, &input);
	if(r != AMF_OK)
		return fail("AllocSurface", r);
	for(int i = 0; i < 2; i++)
	{
		amf::AMFPlane *plane = input->GetPlaneAt(i);
		CopyPlane(static_cast<uint8_t *>(plane->GetNative()), plane->GetHPitch(),
				src[i], src_stride[i], d->row_bytes, i ? (d->height + 1) / 2 : d->height);
	}
	input->SetPts(d->frame_index * 333333);
	input->SetDuration(333333);
	d->frame_index++;
	r = input->Convert(amf::AMF_MEMORY_DX11);
	if(r != AMF_OK)
		return fail("subir", r);

	r = d->frc->SubmitInput(input);
	if(r != AMF_OK && r != AMF_NEED_MORE_INPUT)
		return fail("SubmitInput", r);

	amf::AMFDataPtr data;
	const ULONGLONG deadline = GetTickCount64() + 40;
	for(;;)
	{
		r = d->frc->QueryOutput(&data);
		if(data || (r != AMF_OK && r != AMF_REPEAT) || GetTickCount64() > deadline)
			break;
		Sleep(1);
	}

	// La primera salida no tiene con qué interpolarse: es una copia
	const bool usable = d->have_previous;
	d->have_previous = true;
	if(!data)
		return (r == AMF_OK || r == AMF_REPEAT || r == AMF_NEED_MORE_INPUT) ? Result::NoOutput : fail("QueryOutput", r);
	if(!usable)
		return Result::NoOutput;

	amf::AMFSurfacePtr output(data);
	if(!output)
		return fail("salida", AMF_NO_INTERFACE);
	r = output->Convert(amf::AMF_MEMORY_HOST);
	if(r != AMF_OK)
		return fail("bajar", r);
	for(int i = 0; i < 2; i++)
	{
		amf::AMFPlane *plane = output->GetPlaneAt(i);
		CopyPlane(dst[i], dst_stride[i], static_cast<const uint8_t *>(plane->GetNative()), plane->GetHPitch(),
				d->row_bytes, i ? (d->height + 1) / 2 : d->height);
	}
	return Result::Ok;
}
