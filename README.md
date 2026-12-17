# Inkframe Public

**Use your free OpenAI API credits to generate and edit images on Mac.** Describe a scene in Codex or Claude Code. Inkframe fills in the prompt and settings so you can check the cost before you start generation.

[Quick start](#quick-start) · [Connect the skill](#connect-the-skill) · [Avoid paid usage](#avoid-paid-usage) · [Privacy](#privacy-and-storage) · [Verification](#engineering-and-verification) · [한국어](README.ko.md)

![Use Free API Credits to generate and edit images with GPT Image 2.6 Flare and Sunburst](docs/images/credits.en.svg)

**macOS 14+ · SwiftUI · Korean interface · Build from source**<br>
OpenAI grants free credits to [eligible accounts](https://help.openai.com/en/articles/20001626-api-credits-benefit-for-eligible-chatgpt-subscriptions).

**Warning · Paid credits may be used.** Inkframe cannot limit requests to free credits. To avoid paid usage, [check your grant and billing settings](#avoid-paid-usage). **If you have a paid balance or are unsure about billing, do not start generation, editing or a batch.**

![Inkframe with the Moonrise prompt, 3072 × 1024 dimensions, medium quality and zero generated images](docs/images/workspace.png)

*Moonrise is ready for review. The prompt and settings describe a 3072 × 1024 looping background. The small moon icon marks the empty gallery. No image has been generated.*

Choose **Flare** for fast iteration or **Sunburst** for fine detail. [Both models](https://developers.openai.com/api/docs/guides/image-generation/) support generation and editing.

## Quick start

**No image API key is needed** to prepare a request and check its estimated cost. Use Xcode or Apple Command Line Tools with Swift 5.10+ and Python 3.9+. There are no external Swift packages.

1. Clone or unzip the source. In Terminal, change to the directory containing `Package.swift`.
2. Run this command to build and open `dist/Inkframe Public.app`.

```sh
./script/build_and_run.sh --verify
```

In **Studio**, choose a work type, enter a prompt and click **적용 설정 보기**. You can inspect the composed prompt, dimensions and estimate without calling the Images API.

## Connect the skill

**Even when you start in Claude Code, OpenAI’s GPT Image handles generation and editing.** Codex and Claude Code use the same skill to create projects and load prompts and settings. When you start a job in Inkframe, the app sends the image request with its configured OpenAI API key. Chat usage is separate. **Never paste your API key into chat.**

If you want to work from chat, run this command in the same directory to link the [shared skill](skills/inkframe-public/SKILL.md). You can also use the app on its own.

```sh
./script/link_skills.py
```

**Keep the Inkframe Public window open.** Sign in to [Codex](https://developers.openai.com/codex/skills/) or [Claude Code](https://code.claude.com/docs/en/skills) and start a new chat in this repository. Try a request without naming the skill.

> In Inkframe, create a game project called Pinewood. Set up a looping background of misty pines at 3072 × 1024, medium quality. Load the prompt and settings only. Don’t generate an image.

If the client doesn't select the skill, use the explicit invocation below. Use different project names when trying both clients. The two illustrated examples create the same Moonrise project, so use only one.

![Example requests beginning with $inkframe-public in Codex and /inkframe-public in Claude Code to prepare the Moonrise settings](docs/images/workflow.en.svg)

<details>
<summary>Copy the skill command and request</summary>

**Codex**

```text
$inkframe-public Create a game project called Moonrise. Set up a looping background of moonlit pines in mist. 3072 × 1024, medium quality. Don’t generate yet.
```

**Claude Code**

```text
/inkframe-public Create a game project called Moonrise. Set up a looping background of moonlit pines in mist. 3072 × 1024, medium quality. Don’t generate yet.
```

</details>

The app opens **현재 그림의 적용 설정** for review. The **$0.0261** shown in the screenshot is the estimate for one image with that prompt and those settings. Choose **닫기** to close the sheet and keep the settings. No image API request has been sent.

<details>
<summary>See the final prompt and estimate in the app</summary>

<p align="center">
  <img src="docs/images/review.png" width="550" alt="Review sheet with the preset instructions, scene description, size and estimated cost">
</p>

</details>

**Check which project instructions were applied** in **적용 설정 보기**. A new project with no style or avoidance rules shows **공통 지침 미적용**. Work types such as looping backgrounds and app icons can still add their own instructions.

<details>
<summary>App permissions, missing receipts and applied instructions</summary>

- **Running app.** The helper delivers settings to the open window. There is no need to relaunch the app or grant Full Disk Access. After updating, quit the previous build and rerun the build command in this checkout.
- **Closed app.** The helper asks macOS to start Inkframe Public. Noninteractive Codex sessions may be unable to approve this. If you see `No draft was sent`, open this checkout’s `dist/Inkframe Public.app` and repeat your request. Quit any other copy first.
- **No receipt or `Delivery not confirmed`.** Check the project list and prompt before retrying. Do not resend a request that already arrived. For `Draft rejected`, finish any running job, close settings and review sheets, and check the target project.
- **Reading the response.** `common` indicates whether the composed prompt includes any project rules. `styleApplied` and `avoidApplied` identify which ones. Blank or disabled rules are excluded. Avoidance instructions alone can make `common=true` while `styleApplied=false`.

</details>

<details>
<summary>Build location, link checks and removal</summary>

The build script creates an ad hoc signed app at `dist/Inkframe Public.app`. Use `--build` to build without launching. Quit the public app before rebuilding.

The script links [one local skill](skills/inkframe-public/SKILL.md) into [Codex](https://developers.openai.com/codex/skills/) and [Claude Code](https://code.claude.com/docs/en/skills). It stops on a conflicting entry. Use `--client codex` or `--client claude` for a single client and `--remove` to unlink this checkout. Keep the repository in place while linked. Start a new local session if the skill list is stale.

This repository scopes unqualified Inkframe requests to the public build. In another working directory with similarly named integrations, say “Inkframe Public” to disambiguate, or use `$inkframe-public` in Codex and `/inkframe-public` in Claude Code. No UI automation is needed.

After opening the app once, run these commands to check the links. `projects` returns `status=ready` when the helper can read the local project list. It hides project names. An old list can still return `ready` even if the app is missing.

```sh
"$HOME/.agents/skills/inkframe-public/scripts/inkframe" projects
"$HOME/.claude/skills/inkframe-public/scripts/inkframe" projects
```

To check that both paths can call the built app, ask for game templates. Look for `scroll` (반복 배경) in both results. No image API key is needed. Use the chat example above to check skill selection in your client.

```sh
"$HOME/.agents/skills/inkframe-public/scripts/inkframe" types --kind game
"$HOME/.claude/skills/inkframe-public/scripts/inkframe" types --kind game
```

</details>

<details>
<summary>Preview and load a request directly from Terminal</summary>

Run these commands from the directory containing `Package.swift`. They select **Studio** explicitly so the example also works after you create Moonrise. If you renamed Studio, use its current name.

```sh
ik=./skills/inkframe-public/scripts/inkframe
"$ik" types --project Studio
"$ik" preview --project Studio --direct --size 1200x628 --prompt "Three green leaves at sunrise"
```

`preview` reports the settings, estimate and a `previewID` without changing the app. This example plans a 1200 × 640 API canvas and a 1200 × 628 center crop. To load the settings, replace `preview` with `open --expect <previewID>` using the returned ID and identical arguments. A changed request fails before handoff. A receipt with `status=loaded` and `generated=false` means the settings are ready to review. Inspect the final prompt and filenames in the app.

Use `--direct` to skip a work type or `--prompt -` to read the prompt from standard input.

### New projects

Run `"$ik" types --kind game` to see game templates. The other categories are `app` and `design`. Use the following pattern for a new project with its initial settings.

```sh
"$ik" preview --new-project "Tides" --kind game --type scroll --prompt "Fishing boats at sunrise"
```

After checking the preview, run the same command with `open --expect <previewID>` in place of `preview`. Previewing leaves the project list untouched. The app rechecks the name and template before saving. A successful response includes `createdProject` and `status=loaded`. An existing or archived name is rejected, including on a retry. For an existing project, use `--project "Tides"` instead of `--new-project` and `--kind`.

To create only an empty project, use `"$ik" create --name "Print" --kind design`. It returns `status=created`. Neither action links a folder or generates images. If a receipt is missing, check the active request in the app before retrying.

</details>

## Avoid paid usage

If your grant runs out or expires, [OpenAI may use purchased credits](https://help.openai.com/en/articles/20001626-api-credits-benefit-for-eligible-chatgpt-subscriptions). Inkframe cannot read your balance or choose which credits OpenAI applies.

1. **Check the grant.** Review [eligibility and activation](https://developers.openai.com/api/docs/guides/chatgpt-api-credits). For the organization that owns your API key, open [Credit grants](https://platform.openai.com/settings/organization/billing/credit-grants) and check the remaining amount and expiry.
2. **Check for paid usage.** In the same organization's [Billing](https://platform.openai.com/settings/organization/billing/overview), check for a paid balance, Auto Recharge and postpaid billing. Turning off Auto Recharge leaves existing purchased credits available. To avoid paid usage, cancel if any of these apply or if you are unsure.
3. **Review the estimate.** Use **적용 설정 보기** to inspect the prompt and estimated cost without an image API key. To run a job, verify your key via **API 연결 → 모델 접근 확인**. Inkframe stores verified keys in macOS Keychain. This check does not verify your balance.

Use **적용 설정 보기** to review the prompt and estimate. The final confirmation shows a short note below the estimate that paid credits may be used when free credits run out. Clicking **생성 시작** (generate), **편집 시작** (edit) or **일괄 생성 시작** (start batch) sends the request.

The batch total covers pending items only. Your grant could run out partway through a run. Run one image at a time if you need to check your balance between requests.

**The monthly budget uses this Mac’s local history.** Inkframe stops before the next request if its estimate exceeds the remaining budget (default USD 5 per month) or OpenAI reports exhausted credits. Other apps and teammates are outside this count. [Billing cutoffs may be delayed](https://help.openai.com/en/articles/8264644-setting-up-and-managing-prepaid-api-billing). The monthly budget cannot prevent paid usage. Check [OpenAI usage](https://platform.openai.com/usage) before retrying an interrupted request.

## Privacy and storage

| Step | What gets shared? |
| --- | --- |
| Chat in Codex or Claude Code | Your message, file paths passed as arguments and tool responses can appear in the conversation. The `preview` and `open` responses include the selected project and work type, settings, reference count and estimated cost. They omit the composed prompt, project notes and filenames. |
| Review settings in Inkframe | The helper uses a temporary directory private to your macOS user and cleans up the files after waiting for a receipt. Inkframe saves the prompt and selected reference paths on your Mac. This step makes no image API call. |
| Verify model access | Inkframe uses your key to look up the selected model at OpenAI. It stores verified keys in macOS Keychain under `org.inkframe.public` and ignores environment and dotenv keys. |
| Start generation, editing or a batch | Inkframe sends the [composed prompt](Sources/Inkframe/Artwork.swift), generation settings and copies of selected images to OpenAI. The prompt includes the selected work type’s title and instructions, plus any enabled style and avoidance rules. Inkframe does not automatically add project notes or source paths to the prompt. |

**Before sharing**, remember that `projects --list` reveals all active project names and categories. Screenshots may show final prompts and filenames. Faces and document text remain visible after metadata removal.

- `~/Library/Application Support/Inkframe Public/` holds projects, settings, notes and linked paths.
- `~/Pictures/Inkframe Public/` holds images and JSON history that can include prompts and reference paths. Keep both folders out of public repositories.

<details>
<summary>Reference image formats and upload limits</summary>

The app applies orientation, converts the copy to sRGB and strips source metadata such as GPS and author. JPEG stays JPEG. PNG and WebP are encoded as PNG. Colors and file size can change. Inkframe accepts up to four still images of up to 48 megapixels each. Uploads stop if conversion fails or the original or cleaned files exceed 20 MB each or 40 MB total. Local originals are unchanged.

</details>

## Engineering and verification

**Version 0.2.7** passed 48 Swift tests and 19 Python tests on macOS.

- In a Codex workspace sandbox, a new project and settings reached the running app. Denying a launch left the saved project list unchanged. Opening the app manually and retrying succeeded.
- Tests compared the composed prompt with the reported flags for empty, style-only, avoidance-only and disabled project rules.
- The [release checker](script/check_privacy.py) validates the source inventory and hashes of six documentation figures. Review new files and commits separately.

- **Live image generation, editing and billing remain unverified.** Tests used simulated responses to check when requests run and when the budget stops them.

| What can go wrong? | What Inkframe checks |
| --- | --- |
| A request changes after preview | The [helper](skills/inkframe-public/scripts/inkframe) compares the preview ID. The [app](Sources/Inkframe/AgentDraft.swift) rechecks project settings and file hashes, then saves the previous nonempty request if needed. |
| A project has different output sizes | A [size planner](Sources/Inkframe/OutputSize.swift) selects the API canvas, shows the export size and retains the original when cropping or resizing. |
| A batch stops after a request | The [batch history](Sources/Inkframe/Batch.swift) records each attempt. It skips verified outputs and pauses for review if the outcome is uncertain. |
| A photo contains GPS data | The [upload path](Sources/Inkframe/ReferenceUpload.swift) applies orientation and rebuilds a copy from pixels. If that fails, the request stops. |

<details>
<summary>Choosing a project and running a batch</summary>

- **Explicit input selection.** Projects start with no folder linked. In **설정 → 폴더 선택**, choose a source folder for relative batch references and automatic project selection from a working directory. Linking a folder attaches no files. On a fresh install the helper uses Studio automatically. With multiple projects, the closest linked parent wins. If none matches, pass `--project` with the project name. An explicit project name takes precedence.
- **Resumable batches.** Use **일괄 생성** to inspect a local JSON list for the current project. See [the batch format](Sources/Inkframe/Batch.swift) for the job fields. Opening a list leaves all requests pending until you confirm. Batch history records an identifier before each request. Reopening a list skips completed items only after checking the saved plan, original settings and PNG dimensions. A missing receipt or changed request stops the batch for review. Check usage before retrying an uncertain job.

</details>

<details>
<summary>Offline checks and scope</summary>

To test automatic skill selection, ask each client to create a different project without naming the skill. Look for the project and prompt in the app and a receipt with `status=loaded` and `generated=false`. The `projects` and `preview` commands alone do not confirm a save.

The Swift test suite uses XCTest. If you see `no such module 'XCTest'` with Command Line Tools, select full Xcode for the test run. Building the app and running the Python tests work with Command Line Tools alone.

```sh
swift test
python3 -m unittest discover -s Tests -p 'test_*.py'
python3 script/check_privacy.py
```

Tests cover prompt composition, folder isolation, reference changes, cropping, budget stops, interrupted batches, preview matching and skill links. They use temporary workspaces and simulated responses. They do not verify live model access or billing.

</details>

<details>
<summary>Privacy checks before sharing source</summary>

Archiving the entire working directory can include local paths and caches from ignored folders such as `.build/`. Use the [release checker](script/check_privacy.py) to package only the files on its reviewed list. It preserves existing ZIPs.

```sh
python3 script/check_privacy.py --zip ../Inkframe-Public-source.zip
```

Before publishing, review staged changes and the author name and email. A [GitHub noreply address](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address) still leaves the author name visible in commits. In a checkout with no existing hooks, run `git config --local core.hooksPath .githooks` to enable the pre-push check. If you have hooks, integrate the checker into them. It scans outgoing commit history, including removed files, and supports branches and lightweight tags. This local hook does not cover other clones or web uploads.

Review new files before adding them to `FILES` in the checker. It flags common credentials, local paths, email addresses and Korean mobile numbers. Check names, free text, screenshots, author details and the staged diff yourself. Pattern matching can miss sensitive data.

The six figures under `docs/images/` are checked by path and SHA-256 in `FIGURES`. Review each replacement for private content and metadata before updating the approved digest. The banner and conversation examples are illustrations. Both screenshots show a temporary workspace. No sample project is installed.

</details>
