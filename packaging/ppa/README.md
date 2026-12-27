# Ubuntu PPA source package (staged)

`make-ppa-source.sh` builds the unsigned source package for one Ubuntu series
from a signed release tarball. It is the Debian main source package
(`packaging/debian-main`) with a PPA version: it builds everything from source
and has no prebuilt binary, which Launchpad's offline builders want.

```
packaging/ppa/make-ppa-source.sh lamboot-tools-X.Y.Z.tar.gz noble [OUTPUT_DIR]
```

It writes `lamboot-tools_<version>~ppa1~noble1.dsc`, the source tarballs and an
unsigned `.changes` file, and prints the commands for the next steps. It signs
nothing and uploads nothing. Signing with the maintainer's key and `dput` to the
PPA are public actions that need approval at the time.

The package leaves out `lamboot-capcheck`, `lamboot-reader` and
`lamboot-inspect`, as the Debian package does; the verdict unit skips on a host
without `lamboot-inspect`. Ubuntu users who want those use apt.lamco.ai.
