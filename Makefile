.PHONY: bootstrap generate build run test uitest install release dmg notarize validate docker-check clean

bootstrap: ; @Scripts/bootstrap.sh
generate: ; @Scripts/generate-project.sh
build: ; @Scripts/build.sh Debug
run: build
	@pkill -x MacSnip || true
	open build.noindex/Build/Products/Debug/MacSnip.app
test: ; @Scripts/test.sh unit
uitest: ; @Scripts/test.sh ui
install: release
	@Scripts/install.sh
release: ; @Scripts/build.sh Release
dmg: ; @Scripts/package.sh
notarize: ; @Scripts/notarize.sh
validate: ; @Scripts/validate.sh
docker-check:
	docker build -t macsnip-tools .
	docker run --rm -v "$(CURDIR)":/work:ro macsnip-tools
clean: ; rm -rf build build.noindex dist MacSnip.xcodeproj
