/* ntsync 기능 시험: /dev/ntsync 열기 -> 세마포어 생성 -> release -> 닫기 */
#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <sys/ioctl.h>
#include <linux/ntsync.h>

int main(void)
{
	struct ntsync_sem_args args = { .count = 0, .max = 2 };
	__u32 count = 1;
	int dev, sem;

	dev = open("/dev/ntsync", O_CLOEXEC | O_RDONLY);
	if (dev < 0) {
		printf("open /dev/ntsync 실패: %s\n", strerror(errno));
		return 1;
	}
	sem = ioctl(dev, NTSYNC_IOC_CREATE_SEM, &args);
	if (sem < 0) {
		printf("NTSYNC_IOC_CREATE_SEM 실패: %s\n", strerror(errno));
		return 1;
	}
	if (ioctl(sem, NTSYNC_IOC_SEM_RELEASE, &count) < 0) {
		printf("NTSYNC_IOC_SEM_RELEASE 실패: %s\n", strerror(errno));
		return 1;
	}
	printf("ntsync OK: sem fd=%d, release 전 count=%u (기대값 0)\n", sem, count);
	close(sem);
	close(dev);
	return 0;
}
