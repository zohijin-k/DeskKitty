.PHONY: build run test format lint package
build:
	bash Scripts/build.sh build
run: build
	open .build/DeskKitty.app
test:
	bash Scripts/build.sh test
format:
	swift format format --in-place --recursive Sources Tests
lint:
	swift format lint --strict --recursive Sources Tests
package: build
	ditto -c -k --keepParent --norsrc --noextattr .build/DeskKitty.app .build/DeskKitty.zip
