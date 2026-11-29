/* log.h - Number formatting on top of the UART driver */
#ifndef LOG_H
#define LOG_H

#include <stdint.h>

void Log_Hex32(uint32_t value);   /* 8 uppercase hex digits, no prefix */
void Log_Dec(uint32_t value);     /* unsigned decimal */

#endif /* LOG_H */
