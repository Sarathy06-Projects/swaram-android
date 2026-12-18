package com.svaram.app.audio

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Canonical recorder contract. Do not guess a sample rate or resample a corrupt file. */
data class RecordingHeader(val rate: Int, val frames: Long) {
    val seconds: Double get() = frames.toDouble() / rate

    companion object {
        fun read(file: File): RecordingHeader? {
            val size = file.length()
            if (size <= 44 || size % 2 != 0L) return null
            val bytes = ByteArray(44)
            file.inputStream().use { java.io.DataInputStream(it).readFully(bytes) }
            val h = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            val rate = h.getInt(24)
            if (h.getInt(0) != 0x46464952 || h.getInt(4).toLong() != size - 8 ||
                h.getInt(8) != 0x45564157 || h.getInt(12) != 0x20746d66 ||
                h.getInt(16) != 16 || h.getInt(20) != 0x00010001 ||
                rate !in setOf(16000, 44100, 48000) || h.getInt(28) != rate * 2 ||
                h.getInt(32) != 0x00100002 || h.getInt(36) != 0x61746164 ||
                h.getInt(40).toLong() != size - 44) return null
            return RecordingHeader(rate, (size - 44) / 2)
        }
    }
}
