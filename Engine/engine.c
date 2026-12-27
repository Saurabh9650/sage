// The smallest possible wrapper around ONNX Runtime: open a model, run it, get floats back.
#include "engine.h"
#include "onnxruntime_c_api.h"
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
static const OrtApi *A; static OrtEnv *E;
static int bad(OrtStatus *s) { if (!s) return 0; fprintf(stderr, "voice engine: %s\n", A->GetErrorMessage(s)); A->ReleaseStatus(s); return 1; }
void *net_open(const char *path, int32_t threads) {
    if (!A) { A = OrtGetApiBase()->GetApi(ORT_API_VERSION); if (!A || bad(A->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "sage", &E))) return 0; if (bad(A->DisableTelemetryEvents(E))) return 0; }
    OrtSessionOptions *o; OrtSession *s = 0; if (bad(A->CreateSessionOptions(&o))) return 0;
    int f = bad(A->SetIntraOpNumThreads(o, threads)) || bad(A->SetSessionGraphOptimizationLevel(o, ORT_ENABLE_ALL)) || bad(A->AddSessionConfigEntry(o, "session.intra_op.allow_spinning", "0")) || bad(A->CreateSession(E, path, o, &s));
    A->ReleaseSessionOptions(o); return f ? 0 : s;
}
int64_t net_run(void *net, const NetIn *in, int32_t n, const char *output, float **out) {
    OrtMemoryInfo *m = 0; OrtValue *v[16] = {0}, *r = 0; const char *names[16]; OrtTensorTypeAndShapeInfo *info = 0; int64_t got = -1; size_t c = 0; float *p = 0;
    if (n > 16 || bad(A->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &m))) return -1;
    for (int i = 0; i < n; i++) { size_t k = in[i].isInt ? 8 : 4; for (int d = 0; d < in[i].rank; d++) k *= in[i].dims[d]; names[i] = in[i].name;
        if (bad(A->CreateTensorWithDataAsOrtValue(m, (void *)in[i].data, k, in[i].dims, in[i].rank, in[i].isInt ? ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64 : ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &v[i]))) goto done; }
    if (bad(A->Run(net, 0, names, (const OrtValue *const *)v, n, &output, 1, &r)) || bad(A->GetTensorTypeAndShape(r, &info)) || bad(A->GetTensorShapeElementCount(info, &c)) || bad(A->GetTensorMutableData(r, (void **)&p))) goto done;
    *out = malloc(c * 4); memcpy(*out, p, c * 4); got = (int64_t)c;
done:
    if (info) A->ReleaseTensorTypeAndShapeInfo(info); if (r) A->ReleaseValue(r); for (int i = 0; i < n; i++) if (v[i]) A->ReleaseValue(v[i]); A->ReleaseMemoryInfo(m); return got;
}
