// The few libpulse-simple declarations we use, so the libpulse dev package
// is not needed to build. Values match pulse/sample.h and pulse/def.h.
#pragma once
#include <stddef.h>
#include <stdint.h>

typedef struct pa_simple pa_simple;
typedef struct {
	int format; // 3 = signed 16-bit little endian
	uint32_t rate;
	uint8_t channels;
} pa_sample_spec;

pa_simple *pa_simple_new(const char *server, const char *name, int dir, const char *dev,
	const char *stream_name, const pa_sample_spec *ss, const void *map, const void *attr, int *error);
int pa_simple_write(pa_simple *s, const void *data, size_t bytes, int *error);
int pa_simple_drain(pa_simple *s, int *error);
void pa_simple_free(pa_simple *s);
