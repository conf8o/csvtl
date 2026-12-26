ElixirでCSVを変換するためのDSLを作るための実装方針

## 思想

- 宣言的
- 簡潔な構文
- 意味が明瞭な記号

## ファイルパスと名前空間

- `lib/` または `test/` からの相対パスを、ファイルのトップレベルのモジュール名と一致させる。モジュール名を `Macro.underscore/1` で変換したパスに `.ex` または `.exs` を付ける。
  - `Csvtl.Types` → `lib/csvtl/types.ex`
  - `Csvtl.TypesTest` → `test/csvtl/types_test.exs`
  - `Fixtures.Card` → `test/fixtures/card.ex`

## 進め方

- `logs/` 配下にアイデアや設計の議論を積んでいく。
  - 命名規則は `<yyyymmdd>_<topic>.md`（トピック名は snake_case）
- `docs/` 配下には、決めたことを積む。
- `docs/` にはなるべく時間が経っても腐らない情報を置き、それを基本設計として実装を進める形をとる。
- `logs/` の情報は明示的な指示がない限り読まず、実装時の参考にするのは `docs/` 配下のファイル。

## ドキュメント

- `README.md` に載せるのは、ライブラリの簡単な紹介と基本的な環境構築コマンド（`mise install`）に限る。
- クラウド環境固有のセットアップやトラブルシューティングは `docs/` 配下に記載する。
