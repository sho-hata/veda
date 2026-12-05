<div align="center">
  <img src="docs/images/veda-icon.png" alt="Veda アプリアイコン" width="112" />
  <h1>Veda</h1>
  <p>
    <strong>トランザム発動＆ウィンドウ残像エフェクトを備えた macOS 向けポモドーロタイマー</strong>
  </p>
  <p>
    <img src="https://img.shields.io/badge/platform-macOS%2014%2B-0f172a?style=flat-square&logo=apple" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/arch-Apple%20Silicon%20%7C%20Intel-1e293b?style=flat-square" alt="Apple Silicon | Intel" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
    <a href="https://github.com/sho-hata/veda/releases/latest/download/Veda.dmg"><img src="https://img.shields.io/badge/Download-Veda.dmg-e11d74?style=flat-square&logo=apple&logoColor=white" alt="Veda.dmg をダウンロード" /></a>
  </p>
</div>

<p align="center">
  <img src="docs/images/demo-trans-am.gif" alt="Veda トランザム起動・カウントダウン・スタンバイ復帰デモ" width="720" />
</p>

## 概要

**Veda** は、コックピットバイザー型コンソールから「トランザム」を発動して 25 分間の集中モードに入れる macOS ネイティブアプリです。

トランザム稼働中は 10 ミリ秒単位のカウントダウンが進むだけでなく、**Veda 本体や他のアプリのウィンドウをドラッグ移動・縮小した際に赤〜マゼンタのトランザム発光残像が連なり**、他アプリのウィンドウ外周にもほのかな赤い発光リム＆グローが灯ります。

<p align="center">
  <img src="docs/images/demo-afterimage.gif" alt="ウィンドウ移動時のトランザム残像エフェクトと赤い発光リムのデモ" width="760" />
</p>

## 主な機能

- **トランザム・ポモドーロタイマー（25 分集中 / 5 分休憩）**
  - コンソールをクリック、または `Space` / `Enter` で約 0.9 秒の起動シークエンスが再生され、25 分間の集中モードに入ります。
  - 下部ノッチの `PAUSE` / `RESUME` で一時停止・再開、`STANDBY`（または `Esc`）で逆再生シークエンスとともにスタンバイへ復帰できます。
  - 25 分経過すると自動でスタンバイ画面へ戻り、5 分間の休憩カウントダウンが開始されます（休憩中でもいつでも再発動可能です）。
- **ウィンドウのトランザム残像エフェクト（他アプリ対応）**
  - トランザム稼働中にウィンドウをドラッグ移動・縮小すると、CoreImage による赤〜マゼンタの発光フィルターを適用した残像トレイルが滑らかに描画されます。
  - Veda 自身のウィンドウに加えて、エディタやブラウザなど**他のアプリのウィンドウ**にも実画面キャプチャによる残像エフェクトが適用されます（画面収録権限が未許可の間は透過シルエットで表示されます）。
  - 仮想デスクトップ（Spaces）の切替や Mission Control 表示時は誤発光しないよう自動で抑止されます。
- **他アプリウィンドウの赤色発光リム＆グロー**
  - トランザム稼働中、他アプリのウィンドウ外周にクリック透過の赤い発光リム＆グローを Z オーダーを保ったまま表示します。
- **初期セットアップ＆権限ガイド**
  - アプリ内からの `/Applications` へのインストール（GN 粒子リングエフェクト付き）と、画面収録権限の許可フローを案内します。

## スクリーンショット

| スタンバイ（通常時） | トランザム稼働中（集中モード） |
| :---: | :---: |
| <img src="docs/images/standby.png" alt="スタンバイ画面" width="440" /> | <img src="docs/images/trans-am-active.png" alt="トランザム稼働中画面" width="440" /> |

## 動作環境

- **OS**: macOS 14.0（Sonoma）以降
- **CPU**: Apple Silicon（M1 以降）/ Intel Mac 両対応（Universal Binary）
- **ビルド環境**（ソースからビルドする場合のみ）: Swift 6.0 以降（Xcode または Command Line Tools）

## インストール方法

### 方法 1: インストーラー（DMG）をダウンロード（おすすめ）

1. 最新版のインストーラーをダウンロードします：
   - **[Veda.dmg をダウンロード（最新版）](https://github.com/sho-hata/veda/releases/latest/download/Veda.dmg)**（または [GitHub Releases](https://github.com/sho-hata/veda/releases) から選択）
2. ダウンロードした `Veda.dmg` を開き、`Veda.app` を `Applications` フォルダへドラッグ＆ドロップします。
3. 初回起動時に macOS の警告が出た場合は、下の「初回起動時の注意」を実行してください。

### 方法 2: Homebrew でインストール

```bash
brew install --cask sho-hata/tap/veda
```

### 方法 3: ソースからビルドしてインストール

```bash
git clone https://github.com/sho-hata/veda.git
cd veda
./scripts/build-dmg.sh        # 現在の Mac 向け DMG を作成（Universal Binary は --universal を追加）
open dist/Veda.dmg
```

`.app` のみビルドして起動する場合は `./scripts/build-app.sh && open dist/Veda.app`、開発用にそのまま実行する場合は `swift run` を利用できます。

### 初回起動時の注意（アドホック署名について）

> [!IMPORTANT]
> 配布用の `Veda.dmg` は Apple の公証を通していないアドホック署名版のため、ダウンロード直後に開こうとすると macOS に「壊れているため開けません」または「開発元を確認できないため開けません」と表示されることがあります。
> その場合は、ターミナルで以下を実行して隔離属性を解除してから起動してください。
> ```bash
> xattr -cr /Applications/Veda.app
> ```

### 画面収録の許可について

> [!NOTE]
> 他アプリウィンドウにも実画面のトランザム残像エフェクトを適用するには、初回起動時のセットアップ画面（いつでも `⌘,` で開けます）から **「画面収録」** を許可してください。
> 1. セットアップ画面の「設定を開く」から **システム設定 → プライバシーとセキュリティ → 画面収録** で `Veda` を ON にします（必要に応じて Veda を再起動します）。
> 2. macOS 15 以降では続けて表示される直接アクセス許可ダイアログで **「許可」** を選択すると、他アプリウィンドウの実画面キャプチャ残像が有効になります。

## 使い方・ショートカットキー

コンソール画面をクリックするか、以下のキーボードショートカットで操作できます。

| キー | 動作 |
| :--- | :--- |
| `Space` / `Enter` | スタンバイ時：トランザム起動<br>稼働中：選択中の下部ノッチボタンを実行（デフォルトは一時停止 / 再開） |
| `←` / `→` / `Tab` | 稼働中の下部ノッチボタン（`PAUSE`・`RESUME` ↔ `STANDBY`）の選択切替 |
| `Esc` | 稼働中：スタンバイへ復帰<br>設定画面表示中：設定画面を閉じる |
| `⌘,` | 初期セットアップ / 権限設定・ショートカット一覧を開く |

## 開発用コマンド

```bash
make setup   # SwiftLint のセットアップ
make format  # swift-format & SwiftLint 自動修正
make lint    # フォーマット・Lint チェック
make test    # ユニットテスト実行
make check   # Lint + テストを一括実行
```

## リリース手順（メンテナー向け）

`v*` タグを push すると、GitHub Actions（[release.yml](.github/workflows/release.yml)）が自動でテスト実行 → Universal Binary 版 `Veda.dmg` のビルド → GitHub Releases 公開 → [sho-hata/homebrew-tap](https://github.com/sho-hata/homebrew-tap) の `Casks/veda.rb` 自動更新まで行います（自動更新にはリポジトリシークレット `HOMEBREW_TAP_TOKEN` の設定が必要です）。

```bash
git tag v1.0.0
git push origin v1.0.0
```

