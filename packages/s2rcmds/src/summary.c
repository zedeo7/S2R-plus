/* Optional native numeric summary kernel for s2rcmds.
 *
 * The public C routine accepts an REALSXP vector, ignores non-finite values
 * (matching the previous pure-R summarize behavior), and returns named N, sum,
 * mean, var, sd, min and max. Variance uses a two-pass sum of squared
 * deviations. On x86-64 with GNU-compatible C, the pair loop is an SSE2
 * assembly routine; other platforms and compilers use the C loop. R code can
 * always request the reference implementation via s2r_summary_stats_r().
 */
#include <R.h>
#include <Rinternals.h>
#include <R_ext/Arith.h>
#include <R_ext/Rdynload.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>

#if defined(__x86_64__) && (defined(__GNUC__) || defined(__clang__))
#define S2R_HAVE_X86_64_ASM 1
#else
#define S2R_HAVE_X86_64_ASM 0
#endif

#if S2R_HAVE_X86_64_ASM
#if defined(_WIN64)
/* Windows x64 assigns argument slots by position: mean occupies the first
 * slot (xmm0/rcx), so the pointer is in rdx and the pair count in r8. */
#define S2R_ASM_PTR "%rdx"
#define S2R_ASM_COUNT "%r8"
#else
#define S2R_ASM_PTR "%rdi"
#define S2R_ASM_COUNT "%rsi"
#endif
#if defined(__APPLE__)
#define S2R_ASM_SYMBOL "_s2r_ssq_dev_asm"
#else
#define S2R_ASM_SYMBOL "s2r_ssq_dev_asm"
#endif

/* double s2r_ssq_dev_asm(double mean, const double *x, size_t pairs)
 * mean is in xmm0 on both Windows x64 and SysV x86-64. It returns the sum of
 * squared deviations for 2 * pairs doubles. The C wrapper handles an odd tail.
 * Only xmm0-xmm3 and r9 are touched; all are volatile on both ABIs. */
__asm__(
  ".text\n"
  ".globl " S2R_ASM_SYMBOL "\n"
  S2R_ASM_SYMBOL ":\n"
  "  movapd %xmm0, %xmm2\n"
  "  unpcklpd %xmm2, %xmm2\n"
  "  pxor %xmm0, %xmm0\n"
  "  mov " S2R_ASM_COUNT ", %r9\n"
  "  test %r9, %r9\n"
  "  jz .Lssq_done\n"
  ".Lssq_loop:\n"
  "  movupd (" S2R_ASM_PTR "), %xmm3\n"
  "  subpd %xmm2, %xmm3\n"
  "  mulpd %xmm3, %xmm3\n"
  "  addpd %xmm3, %xmm0\n"
  "  add $16, " S2R_ASM_PTR "\n"
  "  dec %r9\n"
  "  jnz .Lssq_loop\n"
  ".Lssq_done:\n"
  "  movhlps %xmm0, %xmm1\n"
  "  addsd %xmm1, %xmm0\n"
  "  ret\n"
);
extern double s2r_ssq_dev_asm(double, const double *, size_t);
#endif

static double sum_squared_deviations(const double *x, size_t n, double mean)
{
    size_t pairs = n / 2;
    size_t start = 0;
    double total = 0.0;
#if S2R_HAVE_X86_64_ASM
    if (pairs > 0) {
        total = s2r_ssq_dev_asm(mean, x, pairs);
    }
    start = pairs * 2;
#else
    (void)pairs;
#endif
    for (; start < n; ++start) {
        double deviation = x[start] - mean;
        total += deviation * deviation;
    }
    return total;
}

SEXP s2r_summary_stats_native(SEXP x)
{
    if (TYPEOF(x) != REALSXP) {
        Rf_error("s2r_summary_stats_native expects a numeric REALSXP vector");
    }
    R_xlen_t n = XLENGTH(x);
    const double *values = REAL(x);
    double *finite = NULL;
    if (n > 0) {
        if ((double)n > (double)(SIZE_MAX / sizeof(double))) {
            Rf_error("numeric summary input is too large");
        }
        finite = (double *) R_alloc((size_t)n, sizeof(double));
    }

    long double total = 0.0L;
    double minimum = 0.0;
    double maximum = 0.0;
    R_xlen_t count = 0;
    for (R_xlen_t i = 0; i < n; ++i) {
        double value = values[i];
        if (R_FINITE(value)) {
            if (count == 0) {
                minimum = value;
                maximum = value;
            } else {
                if (value < minimum) minimum = value;
                if (value > maximum) maximum = value;
            }
            finite[count++] = value;
            total += (long double)value;
        }
    }

    double sum = (double)total;
    double mean = NA_REAL;
    double variance = NA_REAL;
    double deviation = NA_REAL;
    double low = NA_REAL;
    double high = NA_REAL;
    if (count > 0) {
        mean = (double)(total / (long double)count);
        low = minimum;
        high = maximum;
    }
    if (count > 1) {
        double squared = sum_squared_deviations(finite, (size_t)count, mean);
        variance = squared / (double)(count - 1);
        deviation = sqrt(variance);
    }

    SEXP answer = PROTECT(Rf_allocVector(REALSXP, 7));
    double *out = REAL(answer);
    out[0] = (double)count;
    out[1] = sum;
    out[2] = mean;
    out[3] = variance;
    out[4] = deviation;
    out[5] = low;
    out[6] = high;
    SEXP names = PROTECT(Rf_allocVector(STRSXP, 7));
    const char *labels[7] = {"N", "sum", "mean", "var", "sd", "min", "max"};
    for (int i = 0; i < 7; ++i) {
        SET_STRING_ELT(names, i, Rf_mkChar(labels[i]));
    }
    Rf_setAttrib(answer, R_NamesSymbol, names);
    UNPROTECT(2);
    return answer;
}

static const R_CallMethodDef CallEntries[] = {
    {"s2r_summary_stats_native", (DL_FUNC) &s2r_summary_stats_native, 1},
    {NULL, NULL, 0}
};

void R_init_s2rcmds(DllInfo *dll)
{
    R_registerRoutines(dll, NULL, CallEntries, NULL, NULL);
    R_useDynamicSymbols(dll, FALSE);
}
