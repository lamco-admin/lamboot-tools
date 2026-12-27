# Copr's SCM build method runs `make -f .copr/Makefile srpm` in a checkout of the
# tag. COPR IS ON STANDBY: nothing triggers it, and no webhook is enabled. The
# first builds are source RPM uploads (packaging/copr/make-srpms.sh); this file
# is for the tag-triggered rebuild that follows, and it reaches the public
# repository only through the publish pipeline.
#
# Copr passes outdir (where the .src.rpm goes) and spec (the spec to build).
outdir ?= .
spec ?= packaging/rpm/lamboot-tools.spec

srpm:
	@version=$$(awk '/^Version:/ { print $$2; exit }' $(spec)); \
	name=$$(awk '/^Name:/ { print $$2; exit }' $(spec)); \
	spectool -g -C "$(outdir)" $(spec) && \
	rpmbuild -bs --define "_sourcedir $(outdir)" --define "_srcrpmdir $(outdir)" \
	    --define "_builddir $(outdir)" $(spec) && \
	echo "$$name $$version"

.PHONY: srpm
