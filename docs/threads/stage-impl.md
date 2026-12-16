# 段階 N: 実装する

- T3 Code: テストが main に入った後に、main から新しい作業ツリー
- 人がやること: 設計を承認する。状態遷移の差分を読む

```
poteto-mode で進めて。architect with checkpoint で設計を示し、私の承認を待って。
SPEC.md の段階 N だけを実装して。acceptance/ は変更しない。
show-me-your-work で判断の記録を残して。

完了条件:
- .stage を N に上げ、make check が通る
- 段階2以降は make accept STAGE=N COUNT=10 も通る
- わざとバグを3つ、1つずつ入れて受け入れテストが失敗することを示し、元に戻す
  （入れるバグは、この段階の規則を破るものを選ぶ）
- push の前に止まり、別スレッドのレビューを待つ。指摘を直したら make push で main に入れる
```

## push の前に、別のスレッドでレビューする

```
interrogate でこの作業ツリーの、origin/main に入っていないコミットをレビューして。ファイルは変更しないで。
意図は SPEC.md の段階 N。
重点: 不可分でない書き込み、WATCH の競合を失敗として扱う処理、ctx の渡し方、
終わらない goroutine、握りつぶされたエラー。
```
