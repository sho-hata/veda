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
    <a href="#インストール方法"><img src="https://img.shields.io/badge/brew-sho--hata%2Ftap%2Fveda-e11d74?style=flat-square&logo=homebrew&logoColor=white" alt="brew install --cask sho-hata/tap/veda" /></a>
  </p>
</div>

<p align="center">
  <img src="docs/images/demo-trans-am.gif" alt="Veda トランザム起動・カウントダウン・スタンバイ復帰デモ" width="720" />
</p>

## 概要
**このアプリケーションは非公式のガンダムOOのファンアプリです。**

**Veda** は、コックピットバイザー型コンソールからトランザムを発動して 25 分間の集中モードに入れるホビー用 macOS ネイティブアプリです。

トランザム稼働中は、Veda 本体や他のアプリのウィンドウから GN 粒子が放出され、ドラッグ&ドロップ移動で残像エフェクトがつきます。

<p align="center">
  <img src="docs/images/demo-afterimage.gif" alt="ウィンドウ移動時のトランザム残像エフェクトと赤い発光リムのデモ" width="760" />
</p>

## 主な機能

- **トランザム・ポモドーロタイマー（25 分集中 / 5 分休憩）**
  - コンソールをクリック、または `Space` / `Enter` で起動シークエンス（ラファエルガンダムのトランザムを参考）が再生され、25 分間の集中モードに入ります。
  - 下部ノッチの `PAUSE` / `RESUME` で一時停止・再開、`STANDBY`（または `Esc`）でスタンバイへ復帰できます。
  - 25 分経過すると自動でスタンバイ画面へ戻り、5 分間の休憩カウントダウンが開始されます（休憩中でもいつでも再発動可能です）。
- **ウィンドウのトランザム残像エフェクト（他アプリ対応）**
  - トランザム稼働中にウィンドウをドラッグ移動・縮小すると、トランザム風の残像トレイルが滑らかに描画されます。
  - Veda 自身のウィンドウに加えて、エディタやブラウザなど**他のアプリのウィンドウ**にも実画面キャプチャによる残像エフェクトが適用されます（画面収録権限の許可が必要））。

## スクリーンショット

| スタンバイ（通常時） | トランザム稼働中（集中モード） |
| :---: | :---: |
| <img src="docs/images/standby.png" alt="スタンバイ画面" width="440" /> | <img src="docs/images/trans-am-active.png" alt="トランザム稼働中画面" width="440" /> |

## 動作環境

- **OS**: macOS 14.0（Sonoma）以降
- **CPU**: Apple Silicon（M1 以降）/ Intel Mac 両対応（Universal Binary）
- **ビルド環境**（ソースからビルドする場合のみ）: Swift 6.0 以降（Xcode または Command Line Tools）

## インストール方法

[Homebrew](https://brew.sh/) でインストールします。

```bash
brew install --cask sho-hata/tap/veda
```

更新するときは次のコマンドを実行します。

```bash
brew upgrade --cask sho-hata/tap/veda
```

Veda は Apple の公証を通していないアドホック署名版です。Homebrew はインストール時に隔離属性を外すので、Gatekeeper の警告は表示されず、そのまま起動できます。

### ソースからビルドする場合

```bash
git clone https://github.com/sho-hata/veda.git
cd veda
./scripts/build-app.sh && open dist/Veda.app
```

開発中にそのまま実行する場合は `swift run` を使えます（通知は `.app` として起動したときだけ動きます）。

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

## 今後の予定

以下の機能の追加を予定しています。

- マルートモード
- クアンタムシステム

## 開発用コマンド

```bash
make setup   # SwiftLint のセットアップ
make format  # swift-format & SwiftLint 自動修正
make lint    # フォーマット・Lint チェック
make test    # ユニットテスト実行
make check   # Lint + テストを一括実行
```
A

