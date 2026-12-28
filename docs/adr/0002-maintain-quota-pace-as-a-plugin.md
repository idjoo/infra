# Maintain quota pace as a separate plugin

CLIProxyAPI loads the read-only `omc-pace` plugin. Oh My CPA displays a separate Pace page in its sidebar. This lets us update both applications without maintaining a fork.

## Repository boundaries

Maintain the source, tests, and Woodpecker build in the public [idjo/omc-pace](https://git.idjo.cc/idjo/omc-pace) repository on Gitea. Use the MIT license. Mirror the repository to the public [idjoo/omc-pace](https://github.com/idjoo/omc-pace) repository on GitHub.

Publish archives on GitHub Releases and provide a custom registry for the Oh My CPA Store. Prepare the community registry entry for review. Submit it only after tests and approval.

## Installation

Use the Oh My CPA Store to install, update, and remove plugins. Flux manages persistent storage for the CLIProxyAPI plugin directory. PostgreSQL stores the configuration, but Kubernetes discards plugin files in temporary storage when it replaces the pod.

## Scope

Show the quota pace for each provider and each account when the provider supplies enough data. Use the Oh My CPA theme and responsive layout with the pace markers and segmented bars from T3 Code. Keep account management and routing in Oh My CPA.
