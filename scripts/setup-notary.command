#!/bin/bash
# Run in Terminal. Apple's own prompt reads the app-specific password.
set -euo pipefail
profile="${APPDUET_NOTARY_PROFILE:-AppDuet}"
team="${APPLE_TEAM_ID:-}"
if [[ -z "$team" ]]; then
    team=$(security find-identity -v -p codesigning | sed -nE 's/.*Developer ID Application: .*\(([A-Z0-9]{10})\)".*/\1/p' | sort -u)
fi
if [[ ! "$team" =~ ^[A-Z0-9]{10}$ ]]; then
    echo "Set APPLE_TEAM_ID to your 10-character Developer ID team and try again." >&2
    exit 1
fi
echo "AppDuet · Apple 公证设置 / Notary setup"
echo "Team $team     Keychain profile $profile"
if xcrun notarytool history --keychain-profile "$profile" --output-format json >/dev/null 2>&1; then
    echo "配置已可用 / Profile is ready."
    exit 0
fi
echo
echo '在 account.apple.com → 登录与安全 → App 专用密码，为 AppDuet 生成密码。'
echo 'Use an app-specific password, never your main password. Keep it out of chat.'
echo '输入开发者 Apple 账户邮箱后，在 Apple 工具的隐藏密码提示处粘贴专用密码。'
read -r -p 'Developer Apple ID (email): ' account
[[ "$account" == *@* ]] || { echo "No Apple ID provided."; exit 1; }
xcrun notarytool store-credentials "$profile" --team-id "$team" --apple-id "$account" --validate
echo "配置已存入本机钥匙串 / Saved in Keychain. Return to AppDuet."
