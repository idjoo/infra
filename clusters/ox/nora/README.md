# NORA on ox

Use `pkg.idjo.cc` for OCI clients and `https://pkg.idjo.cc/npm/` for npm.
Both require authentication. Missing Docker and npm packages stay local.
The chart runs a single replica with a Recreate strategy. Package objects live
in the private `idjo-pkg` bucket in Singapore. Preserve the local `nora-data`
PVC too, since it holds API tokens. A lost PVC requires reissuing those tokens.

The bootstrap user is `admin`. From a trusted operator shell with cluster
access, sign in without printing the password.

```sh
kubectl -n nora get secret nora-auth -o jsonpath='{.data.password}' |
  base64 -d | docker login pkg.idjo.cc -u admin --password-stdin
```

Use expiring read tokens for Flux and Kubernetes pulls. NORA 1.4.15 static
write tokens apply registry-wide. Keep them out of untrusted builds and
pull requests. CI tokens and their scoping: `../woodpecker/README.md`.

Manage the bucket and IAM in `clouds/oci/nora.tf`. Generate Customer Secret
Keys outside OpenTofu so they stay out of state. Rotate both fields in
`nora-storage.sops.yaml` together and restart the deployment. Verify a
push and pull before retiring the old key. The chart reads credentials
from the environment at startup.

Watch storage consumption across both registry buckets during migration.
The lifecycle policy aborts incomplete multipart uploads after seven days.
It does not delete published versions. Keep Gitea Packages available until
all consumers have switched and rollback references have been checked.
