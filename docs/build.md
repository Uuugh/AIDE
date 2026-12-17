## Build secrets (optional)
```text
1. hub.docker.com → Account settings (profile circle in upper rt corner) → Personal access tokens → Generate new token
   Description                      AIDE
   Expiration                       None
   Repo Permissions                 Repo Read Only
   Allow Cloud Sandboxes access     Enabled
   > Generate > Copy Token

2. GitHub repo: Settings → Secrets and variables → Actions → Secrets tab → New repository secret:
   Name                             AIDE
   Secret                           the token you copied
   > Add Secret
   Own copy of the repo: also add a variable (Variables tab) DOCKERHUB_USERNAME with your user name.
```
