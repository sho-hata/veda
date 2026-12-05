#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
    echo "Usage: $0 <version> <sha256|:no_check> [output_path]" >&2
    exit 1
fi

VERSION="${1#v}"
SHA256="$2"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUTPUT_PATH="${3:-${ROOT_DIR}/dist/veda.rb}"

if [[ "${SHA256}" == ":no_check" ]]; then
    SHA_LINE="  sha256 :no_check"
else
    SHA_LINE="  sha256 \"${SHA256}\""
fi

mkdir -p "$(dirname "${OUTPUT_PATH}")"

cat > "${OUTPUT_PATH}" << EOF
cask "veda" do
  version "${VERSION}"
${SHA_LINE}

  url "https://github.com/sho-hata/veda/releases/download/v#{version}/Veda.dmg"
  name "Veda"
  desc "トランザム発動＆ウィンドウ残像エフェクトを備えた macOS 向けポモドーロタイマー"
  homepage "https://github.com/sho-hata/veda"

  depends_on macos: ">= :sonoma"

  app "Veda.app"

  # アドホック署名のため、Gatekeeper に起動を止められないよう隔離属性を外す
  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/Veda.app"]
  end

  zap trash: [
    "~/Library/Preferences/com.sho-hata.veda.plist",
  ]

  caveats <<~EOS
    Veda はアドホック署名で配布されています。
    インストール時に隔離属性を外しているため、通常はそのまま起動できます。

    他アプリのウィンドウにも実画面のトランザム残像を適用するには、
    起動後のセットアップ画面（⌘,）から「画面収録」を許可してください。
  EOS
end
EOF

echo "Generated Homebrew Cask: ${OUTPUT_PATH} (version=${VERSION})"
