# CareID Backend for aaPanel

**BLOCKED — release candidate for review.** The empty-database migration rehearsal failed. Do not expose this candidate or run its migration command on an existing database. See [the build report](BUILD_REPORT.md) and [the aaPanel installation guide](deployment/aapanel/README.md).

The ZIP contains a source-and-build release. Node 22 and dependencies are installed on the Linux host. The planned application endpoint is https://careapi.vnvision.in/api/v1. The Node process binds to loopback port 7986. No server deployment has been performed.

The archive already contains a `backend/` directory. Extract once into `/www/wwwroot/careapi.vnvision.in` so the app ends up at `/www/wwwroot/careapi.vnvision.in/backend`. The `deployment/` directory and this file are siblings. Keep the archive and extracted tree outside the active Nginx document root and remove the uploaded ZIP from publicly served locations. Never serve source files or clinical uploads as static files.
