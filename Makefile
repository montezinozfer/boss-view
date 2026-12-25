SCHEME := BossView
PROJECT := BossView.xcodeproj
DERIVED := build
APP := $(DERIVED)/Build/Products/Debug/BossView.app

.PHONY: gen build run test test-core test-render clean

## Generate the Xcode project (macOS only)
gen:
	xcodegen generate

## Build the app (macOS only)
build: gen
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Debug \
		-destination 'platform=macOS' -derivedDataPath $(DERIVED) build

## Build and open the app (macOS only)
run: build
	open $(APP)

## Run all package tests (macOS)
test: test-core test-render

## Run BossViewCore tests (macOS or Linux)
test-core:
	swift test --package-path Packages/BossViewCore

## Run BossViewRender tests (macOS only)
test-render:
	swift test --package-path Packages/BossViewRender

clean:
	rm -rf $(DERIVED) $(PROJECT) Packages/*/.build
