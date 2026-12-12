# Synthetic sshd failures (syslog format) from a documentation address: regression control for SSH detection.
import datetime, sys
t = datetime.datetime(2026, 12, 12, 2, 0, 0)
L = ["%s lab sshd[%d]: Failed password for invalid user admin%d from 198.51.100.99 port %d ssh2" %
     ((t + datetime.timedelta(seconds=i * 0.5)).strftime("%b %d %H:%M:%S"), 2000 + i, i, 40000 + i) for i in range(14)]
open(sys.argv[1], "w").write("\n".join(L) + "\n")
