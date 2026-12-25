SCHEME := BossView
PROJECT := BossView.xcodeproj
# Build output lives outside the project on purpose: folders synced by iCloud
# (Desktop, Documents) add Finder metadata to the .app and code signing fails
# with "resource fork, Finder information, or similar detritus not allowed".
DERIVED ?= $(HOME)/Library/Caches/BossView/build
# Debug for development, Release for measuring: make run CONFIG=Release
CONFIG ?= Debug
APP := $(DERIVED)/Build/Products/$(CONFIG)/BossView.app

.PHONY: gen build run test test-core test-render clean

## Generate the Xcode project (macOS only)
gen:
	xcodegen generate

## Build the app (macOS only)
build: gen
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) \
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
	rm -rf $(DERIVED) build $(PROJECT) Packages/*/.build
