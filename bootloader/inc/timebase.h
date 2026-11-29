/* timebase.h - 1 ms system tick based on SysTick */
#ifndef TIMEBASE_H
#define TIMEBASE_H

#include <stdint.h>

/* Core clock assumed for the tick reload value (HSI, no PLL). */
#define TIMEBASE_CORE_HZ (16000000UL)

void     Timebase_Init(void);
uint32_t Timebase_GetMs(void);   /* ms since Timebase_Init(), wraps at 2^32 */

#endif /* TIMEBASE_H */
