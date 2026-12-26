module main

import encoding.binary

#flag -I @VMODROOT
#flag -l:libpulse-simple.so.0
#include "pulse_simple_min.h"
#flag -l:libsndfile.so.1
#include "sndfile_min.h"

@[typedef]
struct C.pa_simple {}

@[typedef]
struct C.pa_sample_spec {
	format   int
	rate     u32
	channels u8
}

fn C.pa_simple_new(server &char, name &char, dir int, dev &char, stream_name &char, ss &C.pa_sample_spec, map voidptr, attr voidptr, error &int) &C.pa_simple
fn C.pa_simple_write(s &C.pa_simple, data voidptr, bytes uint, error &int) int
fn C.pa_simple_drain(s &C.pa_simple, error &int) int
fn C.pa_simple_free(s &C.pa_simple)

@[typedef]
struct C.SNDFILE {}

@[typedef]
struct C.SF_INFO {
	frames     i64
	samplerate int
	channels   int
}

fn C.sf_open(path &char, mode int, info &C.SF_INFO) &C.SNDFILE
fn C.sf_readf_float(file &C.SNDFILE, out &f32, frames i64) i64
fn C.sf_strerror(file &C.SNDFILE) &char
fn C.sf_close(file &C.SNDFILE) int

const sfm_read = 0x10

// Longer files are cut here, so one notification cannot play a whole song.
const max_seconds = 10

const pa_stream_playback = 1
const pa_sample_s16le = 3

struct Sound {
	rate     u32
	channels u8
	pcm      []u8
}

// parse_wav reads a 16-bit PCM WAV file.
fn parse_wav(data []u8) !Sound {
	if data.len < 12 || data[0..4].bytestr() != 'RIFF' || data[8..12].bytestr() != 'WAVE' {
		return error('chime.wav is not a WAV file')
	}
	mut rate := u32(0)
	mut channels := u8(0)
	mut pos := 12
	for pos + 8 <= data.len {
		id := data[pos..pos + 4].bytestr()
		size := int(binary.little_endian_u32(data[pos + 4..pos + 8]))
		start := pos + 8
		if size < 0 || size > data.len - start {
			return error('chime.wav is truncated')
		}
		if id == 'fmt ' && size >= 16 {
			format := binary.little_endian_u16(data[start..start + 2])
			bits := binary.little_endian_u16(data[start + 14..start + 16])
			if format != 1 || bits != 16 {
				return error('chime.wav must be 16-bit PCM')
			}
			channels = u8(binary.little_endian_u16(data[start + 2..start + 4]))
			rate = binary.little_endian_u32(data[start + 4..start + 8])
		} else if id == 'data' {
			if rate == 0 || channels == 0 {
				return error('chime.wav has no format before its data')
			}
			return Sound{rate, channels, data[start..start + size].clone()}
		}
		pos = start + size + (size & 1)
	}
	return error('chime.wav has no audio data')
}

// load_sound reads any format libsndfile knows: WAV, MP3, OGG, FLAC and more.
fn load_sound(path string) !Sound {
	info := C.SF_INFO{}
	file := C.sf_open(&char(path.str), sfm_read, &info)
	if file == unsafe { nil } {
		reason := unsafe { cstring_to_vstring(C.sf_strerror(file)) }
		return error('cannot read ${path}: ${reason}')
	}
	defer {
		C.sf_close(file)
	}
	if info.channels < 1 || info.channels > 8 || info.samplerate < 1000 || info.samplerate > 192000 {
		return error('cannot play ${path}: unusual audio format')
	}
	limit := info.samplerate * max_seconds
	mut samples := []f32{len: limit * info.channels}
	frames := int(C.sf_readf_float(file, samples.data, i64(limit)))
	if frames <= 0 {
		return error('cannot play ${path}: it has no audio')
	}
	// Fade the end of a cut file so it does not click.
	fade := if frames == limit { info.samplerate / 10 } else { 0 }
	mut pcm := []u8{cap: frames * info.channels * 2}
	for i in 0 .. frames * info.channels {
		left := frames - i / info.channels
		gain := if left < fade { f32(left) / f32(fade) } else { f32(1) }
		push_sample(mut pcm, samples[i] * gain * 32767)
	}
	return Sound{u32(info.samplerate), u8(info.channels), pcm}
}

// at_volume scales the sound. Squaring makes the slider feel even to the ear.
fn (s Sound) at_volume(percent int) Sound {
	if percent >= 100 {
		return s
	}
	gain := f32(percent * percent) / 10000
	mut pcm := []u8{cap: s.pcm.len}
	for i := 0; i + 1 < s.pcm.len; i += 2 {
		push_sample(mut pcm, f32(i16(binary.little_endian_u16(s.pcm[i..i + 2]))) * gain)
	}
	return Sound{s.rate, s.channels, pcm}
}

fn push_sample(mut pcm []u8, value f32) {
	clamped := if value > 32767 {
		f32(32767)
	} else if value < -32768 {
		f32(-32768)
	} else {
		value
	}
	bits := u16(i16(clamped))
	pcm << u8(bits & 0xff)
	pcm << u8(bits >> 8)
}

// play blocks until the sound has finished. The audio stream only exists
// while a chime is playing.
fn (s Sound) play() ! {
	spec := C.pa_sample_spec{
		format:   pa_sample_s16le
		rate:     s.rate
		channels: s.channels
	}
	mut err := 0
	stream := C.pa_simple_new(unsafe { nil }, c'notify-chime', pa_stream_playback, unsafe { nil },
		c'chime', &spec, unsafe { nil }, unsafe { nil }, &err)
	if stream == unsafe { nil } {
		return error('could not open audio (pulse error ${err})')
	}
	defer {
		C.pa_simple_free(stream)
	}
	if C.pa_simple_write(stream, s.pcm.data, uint(s.pcm.len), &err) < 0
		|| C.pa_simple_drain(stream, &err) < 0 {
		return error('could not play audio (pulse error ${err})')
	}
}
