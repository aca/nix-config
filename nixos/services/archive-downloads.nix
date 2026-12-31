{ pkgs, ... }:
{
  systemd.timers."archive-downloads" = {
    wantedBy = [ "timers.target" ];
    enable = true;
    timerConfig = {
      OnUnitActiveSec = "5m";
      OnActiveSec = "0s";
      Unit = "archive-downloads.service";
    };
  };

  systemd.services."archive-downloads" = {
    path = [
      pkgs.fd
      pkgs.rsync
      pkgs.findutils
      pkgs.bash
      pkgs.coreutils
    ];

    # serviceConfig.WorkingDirectory = "/home/rok/Downloads";
    serviceConfig.ExecStart =
      let
        # fd -I --type f --threads=1 --exclude '*.crdownload' -x /run/current-system/sw/bin/timeout 12h rclone --webdav-vendor=rclone --webdav-url='http://archive-0:5005' move --no-check-dest --checksum "{}" ":webdav,webdav:/{}"
        # fd -I --type f --threads=1 --exclude '*.crdownload' -x rsync -avz --no-perms --relative -P --omit-dir-times --remove-source-files "{}" rsync://archive-0/tmp/
        script = pkgs.writeScript "archive-downloads" ''
          #!/usr/bin/env bash
          set -x
          cd /home/rok/Downloads || exit 0

          # Sort NUL-delimited paths by birth time, falling back to modification time.
          move_newest_first() {
            local file timestamp entry
            while IFS= read -r -d $'\0' file; do
              timestamp=$(stat -c %W -- "$file") || continue
              if [ "$timestamp" = 0 ]; then
                timestamp=$(stat -c %Y -- "$file") || continue
              fi
              printf '%s\t%s\0' "$timestamp" "$file"
            done |
              sort -z -t $'\t' -k1,1nr |
              while IFS= read -r -d $'\0' entry; do
                file="''${entry#*$'\t'}"
                timeout 4h rsync -avz --no-perms --relative -P --omit-dir-times --remove-source-files -- "$file" rsync://scratch/scratch/ < /dev/null
              done
          }

          # Move with rsync, excluding temporary files and recently accessed files.

          # move ./done first, do not check modified
          find done -type f \
            ! -name '*.crdownload' \
            ! -name '*.!qB' \
            -print0 | move_newest_first

          find . -type f \
            ! -name '*.crdownload' \
            ! -name '*.!qB' \
            -amin +1 \
            -print0 | move_newest_first


          # # move encoded files to Downloads
          # cd /mnt/archive-0 || exit 0
          # find . -name *.av1.mp4 -type f \
          #   ! -name '*.crdownload' \
          #   ! -name '*.!qB' \
          #   -amin +10 \
          #   -exec mv -v -n "{}" /home/rok/Downloads/ \;

        '';
      in
      "${script}";
  };
}
