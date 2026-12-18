# Uninstall

> [!CAUTION]
> Deleting a sandbox discards its unpulled changes.
> Run `oshbx pull <dir>` first on every repository with unsynced work.

1. Delete the sandboxes and their volumes:

   ```sh
   for name in $(oshbx ls | cut -f1); do openshell sandbox delete "$name"; done
   oshbx prune --volumes
   docker volume ls -q | grep '^osb-' | xargs -r docker volume rm
   ```

   The first line also deletes a sandbox that holds unsynced work.
   Run the last line again if a volume is still in use.

2. Remove the package or the tarball:

   - Debian: `sudo apt remove oshbx`
   - Fedora: `sudo dnf remove oshbx`
   - Tarball: `rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx ~/.config/fish/completions/oshbx.fish`

3. Remove the images, the configuration, the state, and the temporary files:

   ```sh
   docker image ls --format '{{.Repository}}:{{.Tag}}' |
     grep '^oshbx-' | xargs -r docker image rm
   rm -rf ~/.config/oshbx ~/.local/state/oshbx-sync /tmp/oshbx
   ```

4. Delete the sync refs in each repository where you used oshbx:

   ```sh
   git for-each-ref --format='%(refname)' refs/oshbx-sync |
     xargs -r -n1 git update-ref -d
   ```

## What stays

- The profiles and providers of OpenShell.
  Remove them with `openshell profile delete <id>` and `openshell provider delete <id>`.

- The keys in `pass`.

- The entries of `openshell` in the keychain and in the Secret Service.

- `allow_driver_config = true` in `gateway.toml`.

- Any boot hook that runs `oshbx halt`.
