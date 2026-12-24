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

.PHONY: test-core
test-core:
	mkdir -p .build/modules
	swiftc -swift-version 5 -module-cache-path .build/modules Sources/SmartLayout.swift Sources/ScreenProfiles.swift Tests/PlacementTests.swift Sources/LoadStats.swift Sources/FocusSession.swift Tests/FocusTests.swift Sources/TodoList.swift Tests/TodoTests.swift Tests/MemoryPressureTests.swift Sources/Garden.swift Sources/DisplayLayout.swift Sources/IconJournal.swift Tests/GardenTests.swift Tests/Core/main.swift -o .build/CoreChecks
	.build/CoreChecks
