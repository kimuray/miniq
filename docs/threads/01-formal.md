# 01 設計をモデル検査する

- T3 Code: 新しい作業ツリー
- 人がやること: モデルと SPEC.md の対応を確認する。違反が出たら、仕様とモデルのどちらを直すか決める

```
poteto-mode で進めて。
formal/Miniq.tla を TLC で検査できるようにして。現状は formal/README.md にある。
SPEC.md と実装は変更しない。モデルに違反が見つかったら、その実行順序を説明して止まって。

完了条件:
- Q3 の両案（CountInterrupts の TRUE と FALSE）で検査し、結果と状態数を示す
- 検査が効いている証拠として、CheckToken=FALSE と AtomicClaim=FALSE の
  それぞれで違反が見つかることを示す
- make formal で全部を再実行でき、CI でも動く
- formal/README.md を、検査の範囲と限界がわかる内容に更新する
```
