Made In Xcode 26, is for the fan in my [other repo](https://github.com/Kyguyog/RGB-Desk-Fan). (Not public yet)

I have tried to use this in [livecontainer](https://github.com/LiveContainer/LiveContainer) but it can't discover devices while using inside of livecontainer (If you can figure out how to fix it then pls tell me)

## Mac release

The Mac app is built with Mac Catalyst. To build and publish an unsigned DMG, manually run **Build Unsigned WLED Fan Mac App** from the repository's Actions tab. The workflow uploads the DMG as an artifact and publishes it to the `Beta` prerelease.

On the Mac, open the DMG and drag `WLED Fan.app` to Applications. Because this release is unsigned, macOS may block its first launch. After trying to open it, go to **System Settings > Privacy & Security** and choose **Open Anyway** for WLED Fan, then confirm the prompt. Only approve a build from a source you trust. [Apple's instructions for safely opening apps](https://support.apple.com/en-us/102445) have the current steps.
