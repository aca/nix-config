{
  runCommand,
  zig,
  uv,
}:
runCommand "python-dispatch"
  {
    nativeBuildInputs = [ zig ];
  }
  ''
    export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-global
    export ZIG_LOCAL_CACHE_DIR=$TMPDIR/zig-local

    substitute ${./python-dispatch.zig} main.zig \
      --subst-var-by uv ${uv}/bin/uv

    mkdir -p $out/bin
    zig build-exe main.zig \
      -O ReleaseFast -fstrip -fsingle-threaded -mcpu=baseline \
      -femit-bin=$out/bin/python

    ln -s python $out/bin/python3
    ln -s python $out/bin/py
  ''
