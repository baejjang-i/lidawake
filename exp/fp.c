// 다른 프로세스의 phys_footprint(활동 모니터 "메모리")와 누적 wakeup 수를 KB 단위로 출력
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
int main(int c, char **v) {
    struct rusage_info_v2 r;
    if (proc_pid_rusage(atoi(v[1]), RUSAGE_INFO_V2, (rusage_info_t *)&r)) { perror("rusage"); return 1; }
    printf("%-22s footprint %6llu KB  wakeups %llu  cpu %llu\n", c > 2 ? v[2] : "", r.ri_phys_footprint / 1024,
           r.ri_pkg_idle_wkups + r.ri_interrupt_wkups, r.ri_user_time + r.ri_system_time);
    return 0;
}
