#include <stdint.h>
typedef struct { const char *name; const void *data; const int64_t *dims; int32_t rank; int32_t isInt; } NetIn;
void *net_open(const char *path, int32_t threads);
// Returns the number of floats written to *out (free it with free), or -1.
int64_t net_run(void *net, const NetIn *in, int32_t n, const char *output, float **out);
