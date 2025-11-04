# vim-todo

Vim でシンプルにタスク管理をするためのプラグインです。
テキストでタスクを管理し、`INBOX` と `DETAILS` を同期します。

## 特徴

- `T00001` のような連番 ID を自動発行
- タスク作成（INBOX に追加）
- 完了状態の切り替え
- 保存時に `DETAILS` の内容で一覧を更新します（`DETAILS` が正）
- 保存時の自動同期
- 軽量なシンタックスハイライト

## コマンド一覧

| コマンド           | 内容                               |
| ------------------ | ---------------------------------- |
| `:TodoNew`         | 新しいタスクを追加                 |
| `:TodoToggle`      | 現在行のタスクの完了状態を切り替え |
| `:TodoSync`        | INBOX と DETAILS を同期            |
| `:TodoGotoDetails` | 対応する DETAILS への移動          |
| `:TodoLint`        | DETAILS の構造チェック             |

## キーマッピング例

`vimrc` に以下を追記してください。

```vim
nnoremap <silent> <Leader>tn :TodoNew<CR>
nnoremap <silent> <Leader>tt :TodoToggle<CR>
nnoremap <silent> <Leader>ts :TodoSync<CR>
nnoremap <silent> <Leader>gd :TodoGotoDetails<CR>
```

## ファイルタイプ

拡張子 `.todo` のファイルで自動有効化されます。

## 例

```
## INBOX

- [ ] T00001 ---------- 牛乳を買う
- [ ] T00002 2025-05-12 パスポート更新

## DETAILS

### T00001
title: 牛乳を買う
due:
done:

### T00002
title: パスポート更新
due: 2025-05-12
done:
```

## インストール (NeoBundle)

```vim
NeoBundle 'sinotca529/vim-todo'
```
