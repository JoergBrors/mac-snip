.PHONY: bootstrap generate build build-debug build-release run test uitest install doctor signing-check sign dmg pkg \
	notarize verify-release release publish validate docker-check clean check check-live \
	homebrew-init homebrew-check homebrew-generate homebrew-validate homebrew-test homebrew-dry-run homebrew-update \
	release-all

bootstrap: ; @Scripts/bootstrap.sh
generate: ; @Scripts/generate-project.sh
doctor: ; @Scripts/release/doctor.sh
signing-check: ; @Scripts/release/signing-check.sh

build: build-debug
build-debug: ; @Scripts/build.sh Debug
build-release: ; @Scripts/build.sh Release
run: build-debug
	@pkill -x MacSnip || true
	@pkill -x "MacSnip Debug" || true
	open "build.noindex/Build/Products/Debug/MacSnip Debug.app"
test: ; @Scripts/test.sh unit
uitest: ; @Scripts/test.sh ui
# Automated checklist (docs/TESTING.md). UPDATE_DOC=1 writes the results into the document.
check: ; @Scripts/check.sh $(if $(UPDATE_DOC),--update-doc)
check-live: ; @Scripts/check.sh --live $(if $(UPDATE_DOC),--update-doc)
install: build-release
	@Scripts/install.sh

# Production release steps (see docs/RELEASE.md). ARTIFACT=path selects another file for notarize.
sign: ; @Scripts/release/sign.sh
dmg: ; @Scripts/release/package-dmg.sh
pkg: ; @Scripts/release/package-pkg.sh
notarize: ; @Scripts/release/notarize.sh $(ARTIFACT)
verify-release: ; @Scripts/release/verify.sh
release: ; @Scripts/release/release.sh
publish: ; @Scripts/release/publish.sh

# Homebrew distribution (docs/HOMEBREW.md). homebrew-test and homebrew-update (pushes to the tap) need CONFIRM=yes.
homebrew-init: ; @Scripts/release/homebrew.sh init
homebrew-check: ; @Scripts/release/homebrew.sh check
homebrew-generate: ; @Scripts/release/homebrew.sh generate
homebrew-validate: ; @Scripts/release/validate-homebrew.sh
homebrew-test: ; @Scripts/release/homebrew.sh install-test
homebrew-dry-run: ; @Scripts/release/update-homebrew.sh --dry-run
homebrew-update: ; @Scripts/release/homebrew.sh update
# Prepares everything locally (build, sign, notarize, verify, Homebrew dry run). Publishes nothing.
release-all: release homebrew-dry-run
	@echo "Nothing was published. See docs/RELEASE.md for the next step."

validate: ; @Scripts/validate.sh
docker-check:
	docker build -t macsnip-tools .
	docker run --rm -v "$(CURDIR)":/work:ro macsnip-tools
clean: ; rm -rf build build.noindex dist MacSnip.xcodeproj
