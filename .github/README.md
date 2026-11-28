# flytext

キャラクターやモンスターの位置にステータス変化やダメージ・HP回復量を表示するVanaCore専用アドオンです。

## 1. 導入と起動

### 導入手順

1. Zipを展開し、`flytext`フォルダーをVanaCoreの`addons/vanacore/`に配置します。
2. 次の位置に本体ファイルがあることを確認します。

   ```text
   addons/vanacore/flytext/flytext.lua
   ```

3. ゲーム内で次のコマンドを実行します。VanaCoreにより `boot.txt` に追記され、次回クライアント起動以降は自動的にロードされます。

   ```text
   /addon load flytext
   ```

4. `/flytext`で設定画面を開きます。
