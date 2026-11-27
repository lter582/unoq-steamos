/* LSE(ARMv8.1) 원자 명령 시험: -march=armv8.1-a 로 빌드해 실제 LSE 명령이 들어가게 한다. */
#include <stdio.h>
#include <stdint.h>
#include <pthread.h>

#define N 200000
#define T 4

static uint64_t c64; static uint32_t c32; static uint16_t c16; static uint8_t c8;
static uint64_t cas64v, orv, andv = ~0ULL, swpv;

static void *worker(void *arg)
{
	long id = (long)arg;
	for (int i = 0; i < N; i++) {
		__atomic_fetch_add(&c64, 1, __ATOMIC_SEQ_CST);   /* ldaddal  */
		__atomic_fetch_add(&c32, 1, __ATOMIC_RELAXED);   /* ldadd    */
		__atomic_fetch_add(&c16, 1, __ATOMIC_ACQ_REL);   /* ldaddalh */
		__atomic_fetch_add(&c8, 1, __ATOMIC_RELEASE);    /* ldaddlb  */
		uint64_t old = __atomic_load_n(&cas64v, __ATOMIC_RELAXED);
		while (!__atomic_compare_exchange_n(&cas64v, &old, old + 1, 0,
						    __ATOMIC_SEQ_CST, __ATOMIC_RELAXED))
			;                                        /* casal    */
	}
	__atomic_fetch_or(&orv, 1ULL << id, __ATOMIC_SEQ_CST);      /* ldsetal  */
	__atomic_fetch_and(&andv, ~(1ULL << id), __ATOMIC_SEQ_CST); /* ldclral  */
	__atomic_exchange_n(&swpv, (uint64_t)id + 1, __ATOMIC_SEQ_CST); /* swpal */
	return 0;
}

/* cmp 로 'ge'(lt=0) 상태를 만든 뒤 LDSMAXAL 을 실행하고, 플래그가 그대로인지 확인.
 * 메모리 값(5) < 피연산자(9) 라서, 스텁이 내부 cmp 로 플래그를 덮어쓰면 lt=1 로 바뀐다. */
static int maxflag_once(void)
{
	int64_t mem = 5, val = 9, old, a = 2, b = 1;
	int lt;
	__asm__ volatile("cmp %x[a], %x[b]\n\t"
			 "ldsmaxal %x[v], %x[o], [%x[p]]\n\t"
			 "cset %w[r], lt\n\t"
			 : [o] "=&r"(old), [r] "=&r"(lt)
			 : [a] "r"(a), [b] "r"(b), [v] "r"(val), [p] "r"(&mem)
			 : "memory", "cc");
	return old == 5 && mem == 9 && lt == 0;
}

int main(void)
{
	pthread_t th[T];
	for (long k = 0; k < T; k++)
		pthread_create(&th[k], 0, worker, (void *)k);
	for (int k = 0; k < T; k++)
		pthread_join(th[k], 0);

	int ok = c64 == (uint64_t)N * T && c32 == (uint32_t)(N * T) &&
		 c16 == (uint16_t)(N * T) && c8 == (uint8_t)(N * T) &&
		 cas64v == (uint64_t)N * T && orv == 0xF && andv == ~0xFULL &&
		 swpv >= 1 && swpv <= T;
	int mf = 0;
	for (int i = 0; i < 1000; i++)
		mf += maxflag_once();

	printf("  원자 연산: c64=%llu c32=%u c16=%u c8=%u cas=%llu or=%llx swp=%llu -> %s\n",
	       (unsigned long long)c64, c32, c16, c8, (unsigned long long)cas64v,
	       (unsigned long long)orv, (unsigned long long)swpv, ok ? "OK" : "틀림");
	printf("  LDSMAXAL 플래그 보존: %d/1000 -> %s\n", mf, mf == 1000 ? "OK" : "깨짐");
	return (ok && mf == 1000) ? 0 : 1;
}
