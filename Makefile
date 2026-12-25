.PHONY: build run test release dmg verify clean

build:
	bash scripts/bundle.sh debug

run: build
	open .build/debug/Captionary.app

test:
	swift run CaptionaryTests

release:
	bash scripts/bundle.sh release

dmg: release
	bash scripts/package-dmg.sh $(VERSION)

verify:
	@if [ ! -f dist/SHA256SUMS.txt ]; then echo "Run 'make dmg' first." >&2; exit 1; fi
	cd dist && shasum -a 256 -c SHA256SUMS.txt
	@dmg=$$(awk '{print $$2}' dist/SHA256SUMS.txt | head -n1); hdiutil verify "dist/$$dmg"

clean:
	swift package clean
	rm -rf dist
