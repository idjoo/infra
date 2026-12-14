# Glossary

**dragon**: The OCI host machine. It runs the ox cluster and standalone Docker containers.

**ox**: The single-node Kubernetes cluster on dragon. Flux keeps it in line with `clusters/ox` in this repo.

**Stack**: A Docker Compose project on dragon.

**App**: One workload on ox, such as Sonarr or Jellyfin. It gets its own folder under its namespace's folder in `clusters/ox`.

**arr**: The media apps: the *arrs, Jellyfin, Decypharr, Tracearr and the apps that support them. It runs in the arr namespace on ox.

**Media root**: `/var/lib/stacks/media` on dragon. It holds the app config, downloads, library and the Real-Debrid mount, and every arr app sees it at the same path.
