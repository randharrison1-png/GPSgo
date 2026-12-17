// C interface of em_proxy (SideStore/em_proxy, MIT) — the in-app WireGuard loopback.
#include <stdbool.h>

/// level: 0 = DEBUG, 1 = INFO, 2 = WARN, 3 = ERROR. Return true if handled.
typedef bool (*EMProxyLogCallback)(int level, const char *message);

void set_log_callback(EMProxyLogCallback cb);

/// Starts the WireGuard loopback on a UDP address such as "127.0.0.1:51820".
/// 0 on success (or already running), -1 null address, -2 UTF-8 error,
/// -3 invalid address, -4 socket bind failed, -5 crypto init failed.
int start_emotional_damage(const char *bind_addr);

/// 0 on success, -1 if not running, -2/-3 if it could not be stopped cleanly.
int stop_emotional_damage(void);
