# DeepSeek Peak Guard for Codex (English)

[简体中文](README.md) | English

An unofficial Codex skill and `UserPromptSubmit` hook that prevents accidental
DeepSeek API usage during peak-price hours.

The guard runs locally before the model request. During a peak window, Codex
shows a confirmation dialog with **Continue** and **Cancel** buttons. Choosing
Cancel, closing the dialog, or allowing it to time out stops the request without
sending it to DeepSeek. Only an explicit Continue choice reaches the model.

## Features

- Runs before the billable model request
- Uses Beijing time and DeepSeek's weekday peak windows
- Allows all requests during weekends and configured statutory holidays
- Skips non-DeepSeek models
- Handles daylight-independent China Standard Time conversion
- Fails closed during peak hours if the guard cannot complete
- Reads Hook input explicitly as UTF-8 so Windows code pages cannot corrupt it
- Launches the interactive dialog on the user's default Windows desktop
- Cancels automatically if the dialog is not answered within five minutes
- Provides a `继续高峰：` text fallback when a dialog cannot be shown
- Includes no API key, account data, or model credentials

## Requirements

- Codex with `UserPromptSubmit` hook support
- Windows PowerShell 5.1 or later
- The DeepSeek model provider configured in Codex

> DeepSeek's pricing schedule can change. This project is not affiliated with
> DeepSeek or OpenAI. Verify the provider's current pricing documentation.

## Install

1. Copy this repository to:

   ```text
   %USERPROFILE%\.codex\skills\deepseek-peak-guard
   ```

2. Add the following to `%USERPROFILE%\.codex\config.toml` and replace
   `YOUR_USERNAME` with your Windows username:

   ```toml
   [[skills.config]]
   path = 'C:\Users\YOUR_USERNAME\.codex\skills\deepseek-peak-guard\SKILL.md'
   enabled = true

   [[hooks.UserPromptSubmit]]
   matcher = ".*"

   [[hooks.UserPromptSubmit.hooks]]
   type = "command"
   command = 'powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "C:\Users\YOUR_USERNAME\.codex\skills\deepseek-peak-guard\scripts\guard.ps1"'
   timeout = 600
   statusMessage = "Checking DeepSeek peak pricing"
   ```

3. Restart Codex.

4. Approve the hook when Codex asks for hook trust.

Current Codex versions use the `UserPromptSubmit` event name exactly. The
snake-case form `user_prompt_submit` is not equivalent.

## How it works

The hook receives a JSON object containing the active model and prompt. It
checks Beijing time before parsing the prompt:

1. Off-peak: exit immediately and let the request proceed.
2. Peak: parse the UTF-8 payload, check the model, and show a confirmation dialog.
3. Continue: allow the request with a short authorization note.
4. Cancel, close, or timeout: cancel the request.
5. Failure during peak: fail closed and cancel the request.

Off-peak and canceled requests do not add `additionalContext`. Only an explicit
Continue choice or the `继续高峰：` fallback adds a short authorization note.

The dialog is launched by a local child process on the user's default Windows
desktop. It does not call DeepSeek or create model charges. If the window cannot
be created, the request still fails closed.

## Holiday calendar

Add one date per line in `scripts/deepseek-holidays.txt`:

```text
2026-10-01
2026-10-02
```

Lines beginning with `#` are ignored. Weekends are detected automatically.

## Manual tests

Force the peak branch and return a block response without opening a dialog:

```powershell
$inputJson = '{"model":"deepseek-flash","prompt":"test"}'
$inputJson | powershell.exe -NoProfile -STA -ExecutionPolicy Bypass `
  -File .\scripts\guard.ps1 -ForcePeak -TestDecision Deny
```

Test the interactive dialog and timeout behavior. Replace `2` with the desired
number of seconds:

```powershell
$inputJson = '{"model":"deepseek-flash","prompt":"test"}'
$inputJson | powershell.exe -NoProfile -STA -ExecutionPolicy Bypass `
  -File .\scripts\guard.ps1 -ForcePeak -DialogTimeoutSeconds 2
```

Run the interactive test after installing the skill at
`%USERPROFILE%\.codex\skills\deepseek-peak-guard`. Codex's Windows sandbox may
prevent a child process in the cloned directory from creating a desktop window;
the guard safely cancels in that case, while the `-TestDecision Deny` test still
works normally.

If the dialog cannot be shown, resend the full request with `继续高峰：` at the
beginning. This path is only for explicit manual approval.

During off-peak hours, the command below should exit with code `0` and produce
no output:

```powershell
$inputJson = '{"model":"deepseek-flash","prompt":"test"}'
$inputJson | powershell.exe -NoProfile -STA -ExecutionPolicy Bypass `
  -File .\scripts\guard.ps1
```

## Security

Do not commit `%USERPROFILE%\.codex\config.toml`, API keys, auth files, session
logs, or local backups. This repository's `.gitignore` excludes common examples,
but always inspect staged files before publishing.

Guard failures are fail-closed. Exception summaries without message contents are
written to `%TEMP%\deepseek-peak-guard.log`.

## License

MIT
