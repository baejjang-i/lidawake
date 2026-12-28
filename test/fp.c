// 프로세스의 메모리(phys_footprint, 활동 모니터 "메모리"와 같은 값, KB)와 누적 CPU 깨움 횟수를 출력: fp PID
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
int main(int c, char **v) {
    struct rusage_info_v2 r;
    if (c < 2 || proc_pid_rusage(atoi(v[1]), RUSAGE_INFO_V2, (rusage_info_t *)&r)) { perror("rusage"); return 1; }
    printf("%llu %llu\n", r.ri_phys_footprint / 1024, r.ri_pkg_idle_wkups + r.ri_interrupt_wkups);
    return 0;
}
