module main

import encoding.binary
import os

// wav builds a 16-bit mono WAV file.
fn wav(rate u32, samples []i16) []u8 {
	size := u32(samples.len * 2)
	mut data := 'RIFF'.bytes()
	data << binary.little_endian_get_u32(36 + size)
	data << 'WAVEfmt '.bytes()
	data << binary.little_endian_get_u32(16)
	data << [u8(1), 0, 1, 0]
	data << binary.little_endian_get_u32(rate)
	data << binary.little_endian_get_u32(rate * 2)
	data << [u8(2), 0, 16, 0]
	data << 'data'.bytes()
	data << binary.little_endian_get_u32(size)
	for sample in samples {
		data << binary.little_endian_get_u16(u16(sample))
	}
	return data
}

fn sample_at(s Sound, i int) i16 {
	return i16(binary.little_endian_u16(s.pcm[i * 2..i * 2 + 2]))
}

fn load_bytes(name string, data []u8) !Sound {
	path := os.join_path(os.temp_dir(), 'notify_chime_${os.getpid()}_${name}')
	os.write_file_array(path, data)!
	defer {
		os.rm(path) or {}
	}
	return load_sound(path)!
}

fn test_built_in_chime_is_valid() {
	s := built_in_sound()!
	assert s.rate == 44100
	assert s.channels == 1
	assert s.pcm.len > 10000
}

fn test_both_readers_agree() {
	data := wav(8000, [i16(0), 1000, -1000, 32000, -32000])
	a := parse_wav(data)!
	b := load_bytes('agree.wav', data)!
	assert a.rate == b.rate && a.channels == b.channels && a.pcm.len == b.pcm.len
	for i in 0 .. 5 {
		assert (int(sample_at(a, i)) - int(sample_at(b, i))) in [-1, 0, 1]
	}
}

fn test_long_sounds_are_cut_and_faded() {
	s := load_bytes('long.wav', wav(8000, []i16{len: 8000 * 12, init: i16(10000)}))!
	assert s.pcm.len == 8000 * max_seconds * 2
	assert sample_at(s, 0) > 9990
	assert sample_at(s, 8000 * max_seconds - 1) < 100
}

fn test_volume() {
	s := parse_wav(wav(8000, [i16(10000), -10000]))!
	assert sample_at(s.at_volume(100), 0) == 10000
	assert sample_at(s.at_volume(50), 0) == 2500
	assert sample_at(s.at_volume(50), 1) == -2500
	assert sample_at(s.at_volume(0), 0) == 0
}

fn test_bad_files_are_refused() {
	load_bytes('text.wav', 'not a sound'.bytes()) or {
		assert err.msg().contains('cannot read')
		load_bytes('empty.wav', wav(8000, [])) or { return }
		assert false, 'an empty sound was accepted'
		return
	}
	assert false, 'a text file was accepted'
}
