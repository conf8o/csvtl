# クラウド開発環境

リポジトリのルートで `mise install` を実行します。Elixir と Erlang/OTP のバージョンは [mise.toml](../../mise.toml) で指定しています。

Bash で `mix` を直接使うには、現在のシェルで mise の shim を PATH に追加します。

```bash
eval "$(mise activate bash --shims)"
mix --version
```

初回は Hex を導入し、CSV の読み書きに使う NimbleCSV などの依存関係を取得します。

```sh
mix local.hex --force
mix deps.get
mix test
```

Hex の依存取得で証明書エラー（`Unknown CA`）が出る場合は、クラウド環境のシステム CA 証明書を指定します。

```sh
HEX_CACERTS_PATH=/etc/ssl/certs/ca-certificates.crt mix deps.get
```
