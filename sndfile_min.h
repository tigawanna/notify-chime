// The few libsndfile declarations we use, so its dev package is not needed to
// build. The layout matches SF_INFO in sndfile.h.
#pragma once
#include <stdint.h>

typedef struct SNDFILE_tag SNDFILE;
typedef struct {
	int64_t frames;
	int samplerate;
	int channels;
	int format;
	int sections;
	int seekable;
} SF_INFO;

SNDFILE *sf_open(const char *path, int mode, SF_INFO *info);
int64_t sf_readf_float(SNDFILE *file, float *out, int64_t frames);
const char *sf_strerror(SNDFILE *file);
int sf_close(SNDFILE *file);
