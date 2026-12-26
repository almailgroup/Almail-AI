# Almail AI for iPhone and iPad

A native app written in Swift and SwiftUI, with Apple's Liquid Glass. It needs iOS 26 or later. It uses the same server as the website, so there is no second AI key.

## What it does

- Chats with replies that appear as they're written. Stop, continue, try again, and edit with earlier versions kept.
- Photos, camera, PDF, Word, Excel, PowerPoint and text files.
- Searches the web when a question needs it, with links to the pages it used.
- Opens those links on top of the chat, with a button for your own browser.
- Voice typing and read aloud.
- Moving themes, each with its own colors: Aurora in any color, Northern Lights, Kuwait City, Christmas, Night sky, Rain, Ocean, Desert, Forest, Rose, or Plain. They're chosen in Settings, under Customize, with a full preview first.
- Search, pin, rename, share and delete chats, and temporary chats that are never saved.
- English and Arabic, light and dark.
- "Ask Almail AI" in Siri, Shortcuts and Spotlight, a Home Screen and Lock Screen widget, and a Control Center button.

Chats stay on the device. Before the first message, the app asks people to agree that messages go to Google's Gemini.

## Where things are

| Folder | What's in it |
|---|---|
| `App/Core` | The logic: chats and their versions, Markdown, math, reading the server's answers |
| `App/Services` | Sending, saving, files, voice, haptics, Siri |
| `App/Views` | The screens |
| `App/Resources` | Words in both languages, colours, icon, privacy details |
| `Widget`, `Shared` | The widget and Control Center button, and what they share with the app |
| `Tests`, `UITests` | Tests. They use sample answers, never the real server |

## How it's built

You don't need a Mac. Each change to this folder makes GitHub build the app on its own Macs and test it on iOS 26 and iOS 27, and on an iPad. Screenshots are kept with each run for 14 days: open **Actions**, choose a run of **iOS app**, and look under **Artifacts**.

`project.yml` describes the project, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) turns it into an Xcode project. With a Mac, run `./generate.sh` and open `AlmailAI.xcodeproj`.

## Putting it on an iPhone with TestFlight

You need a paid [Apple Developer Program](https://developer.apple.com/programs/enroll/) membership. Steps 1 to 5 are done once.

**1. Register the app's ID.** In [Identifiers](https://developer.apple.com/account/resources/identifiers/list), click **+**, choose **App IDs**, then **App**. Description: `Almail AI`. Choose **Explicit** and enter `com.almailgroup.almailai`. Leave the capabilities alone, then **Continue** and **Register**. The widget's ID, `com.almailgroup.almailai.widgets`, should be registered for you in step 6. If step 6 complains about it, add it the same way.

**2. Create the app.** In [App Store Connect](https://appstoreconnect.apple.com/apps), click **+**, then **New App**. Platform: iOS. Name: `Almail AI`, or another name if that one is taken. Bundle ID: the one from step 1. SKU: any text, such as `almail-ai`. User Access: Full Access.

**3. Create a key.** In [Users and Access › Integrations](https://appstoreconnect.apple.com/access/integrations/api), click **Request Access** if you see it. Under **Team Keys**, generate a key with the **Admin** role. Signing without a Mac needs that role. Download the key, which Apple allows only once, and note the **Key ID** and the **Issuer ID**.

**4. Find your Team ID.** It's under **Membership details** in your [developer account](https://developer.apple.com/account).

**5. Add four secrets to GitHub.** In the repository, open **Settings › Secrets and variables › Actions** and click **New repository secret** for each:

| Name | Value |
|---|---|
| `APPLE_TEAM_ID` | The Team ID |
| `APP_STORE_KEY_ID` | The Key ID |
| `APP_STORE_ISSUER_ID` | The Issuer ID |
| `APP_STORE_KEY` | Everything in the downloaded `.p8` file, opened as text |

Never put the key in a file here, or send it to anyone. This repository is public.

**6. Send the app.** Open **Actions › iOS app › Run workflow** and press **Run workflow**. Without the secrets, it stops and says which ones are missing.

**7. Install it.** When Apple has processed the build, open the app in App Store Connect and choose **TestFlight**. Click **+** next to **Internal Testing**, name the group, and keep automatic distribution on. Add yourself under **Testers**. Then install Apple's **TestFlight** app on the iPhone and accept the email invitation.

For later versions, only step 6 is needed. Each build works for 90 days.

**Testers.** Internal testers are people in your App Store Connect account, up to 100, and Apple doesn't review their builds. External testers can be anyone, up to 10,000, by email or a public link. Apple reviews the first build before they can have it.
