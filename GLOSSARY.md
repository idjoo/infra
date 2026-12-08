# Glossary

**dragon**: The OCI host machine. It runs both Komodo and the ox cluster.

**ox**: The single-node Kubernetes cluster on dragon. Flux keeps it in line with `clusters/ox` in this repo.

**Komodo**: The Docker Compose manager on dragon that runs the Stacks not yet moved to ox.

**Stack**: A group of containers that Komodo deploys together as one compose project (for example `arr` or `homepage`).

**App**: One workload on ox, such as Sonarr or Jellyfin. It gets its own folder under its namespace's folder in `clusters/ox`.

**arr**: The media apps: the *arrs, Jellyfin, qBittorrent, Decypharr, Tracearr and the apps that support them. It was a Komodo Stack and becomes a namespace on ox.

**Media root**: `/var/lib/stacks/media` on dragon. It holds the app config, downloads, library and the Real-Debrid mount, and every arr app sees it at the same path.
