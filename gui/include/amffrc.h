// SPDX-License-Identifier: LicenseRef-AGPL-3.0-only-OpenSSL

#ifndef CHIAKI_AMFFRC_H
#define CHIAKI_AMFFRC_H

#include <cstdint>
#include <memory>
#include <string>

/**
 * Conversor de cuadros de AMD (AMF FRC) para video NV12 o P010 en memoria del sistema.
 * No depende de Qt ni de FFmpeg para poder probarlo por separado.
 */
class AmfFrc
{
	public:
		enum class Result
		{
			Error,
			NoOutput, // todavía no hay un cuadro anterior con el cual interpolar
			Ok
		};

		AmfFrc();
		~AmfFrc();
		AmfFrc(const AmfFrc &) = delete;
		AmfFrc &operator=(const AmfFrc &) = delete;

		/// true si el driver instalado trae AMF. No garantiza que la GPU acepte FRC: eso lo dice Init().
		static bool RuntimePresent();

		bool Init(int width, int height, bool ten_bit);
		/// Olvida el cuadro anterior (saltos, pérdidas): el siguiente Process() no genera nada.
		void Reset();
		/**
		 * Entrega el cuadro actual (Y y UV entrelazado) y escribe en dst el que va a medio camino
		 * entre el anterior y este.
		 */
		Result Process(const uint8_t *const src[2], const int src_stride[2],
				uint8_t *const dst[2], const int dst_stride[2]);
		const std::string &Error() const { return error; }

	private:
		struct Private;
		std::unique_ptr<Private> d;
		std::string error;
};

#endif // CHIAKI_AMFFRC_H
