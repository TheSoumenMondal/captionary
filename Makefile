.PHONY: build run test release clean
build:
	bash scripts/bundle.sh debug
run: build
	open .build/debug/Captionary.app
test:
	swift run CaptionaryTests
release:
	bash scripts/bundle.sh release
clean:
	swift package clean
