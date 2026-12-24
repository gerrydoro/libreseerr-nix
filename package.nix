# Libreseerr as a Nix package: the Flask application source staged in the
# store, plus a `libreseerr-start` wrapper that copies the source to a
# writable data directory (the store is read-only; the app writes config.json,
# requests.json, users.json and secret_key next to itself) and launches
# gunicorn from there.
#
# The NixOS module (nixos-module.nix) owns the systemd unit, the data
# directory and the service registry entry.
{
  lib,
  stdenv,
  python312Packages,
  makeWrapper,
}:

let
  # Python 3.12 environment with all of libreseerr's runtime dependencies
  # (see requirements.txt). gunicorn is included so the `gunicorn` executable
  # is on PATH for the wrapper script.
  pythonEnv = python312Packages.python.withPackages (
    ps: with ps; [
      flask
      flask-login
      ldap3
      requests
      authlib
      gunicorn
    ]
  );
in
stdenv.mkDerivation {
  pname = "libreseerr";
  version = "1.0.0";

  # Source files only – .git, caches and the data directory are excluded.
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.difference (lib.fileset.fileFilter (_: true) ./.) (
      lib.fileset.unions (
        map lib.fileset.maybeMissing [
          ./.git
          ./__pycache__
          ./data
          ./result
          ./.DS_Store
        ]
      )
    );
  };

  nativeBuildInputs = [ makeWrapper ];

  # Values made available to substituteAll in the install phase.
  SOURCE_DIR = "$out/share/libreseerr";
  GUNICORN = "${pythonEnv}/bin/gunicorn";

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/libreseerr
    cp app.py bookshelf.py readarr.py lazylibrarian.py oidc.py $out/share/libreseerr/
    cp -r templates $out/share/libreseerr/
    cp -r static $out/share/libreseerr/
    cp requirements.txt $out/share/libreseerr/

    # Wrapper script: copies the (read-only) store source to a writable data
    # directory, then runs gunicorn from there so the app's data/ path is
    # writable (config.json, requests.json, users.json, secret_key).
    export SOURCE_DIR="$out/share/libreseerr"
    export GUNICORN="${pythonEnv}/bin/gunicorn"
    mkdir -p $out/bin
    substituteAll templates/libreseerr-start.sh $out/bin/libreseerr-start
    chmod +x $out/bin/libreseerr-start

    runHook postInstall
  '';

  meta = with lib; {
    description = "Book request management for Readarr and LazyLibrarian (seerr for books)";
    homepage = "https://github.com/zamnzim/Libreseerr";
    changelog = "https://github.com/zamnzim/Libreseerr/commits/main";
    license = licenses.gpl3Only;
    platforms = platforms.linux;
    mainProgram = "libreseerr-start";
  };
}
