# 棋子視覺 v0.2 實機檢查

日期：2026-12-24。依 `Triaxis_Piece_Design_Technical_Specification_v0.2.md` 與使用者本次指定的 PNG 實作。直接使用該 PNG，不另找圖片、不改名或轉檔。這是第一輪即時材質實作，尚非最終美術。

## 畫面

- [八個角色比較](current/07_eight_roles.png)：上排赤玉、下排青玉；由左至右為將、士、炮、兵。角色文字及陣營外環關閉。
- [與使用者參考圖並排](current/10_reference_comparison.png)：右側原圖未經處理；左側為真實 3D 渲染。
- [等角](current/01_isometric.png)、[側視](current/02_side.png)、[俯視](current/03_above.png)、[仰視](current/04_below.png)。
- [分層](current/05_layer_focus.png)、[選取／保護／陣營環](current/06_state_marks.png)、[高對比](current/08_high_contrast.png)、[灰階](current/09_grayscale.png)。
- [實際對局](updated-ui/6_combat_selected.png)、[對局仰視](updated-ui/6b_from_below.png)、[原版對局](baseline-ui/6_combat_selected.png)。

八角色展示場景僅為視覺測試資料，不代表合法棋局。比較場景把棋子放大 1.5 倍供材質審閱；棋盤及實際對局截圖使用正常尺寸。展示沿用原棋盤世界、燈光與背景；沒有另調展示用照明。

## 修改入口

| 檔案 | 用途 |
|---|---|
| `prototype/ui/piece_visual.gd`（新增） | 共用球體；集中管理四角色尺寸、核心比、粗糙度、玻璃及金邊；逐棋子材質避免淡化互相影響 |
| `prototype/ui/piece_jade.gdshader`（新增） | 局部座標 3D 礦物雲紋、拋光高光、炮小核心自發光 |
| `prototype/ui/piece_glass.gdshader`（新增） | 單球殼、Fresnel、簡化天空反射、古金同心帶及倒角法線 |
| `prototype/ui/board3d.gd` | 以 PieceVisual 取代舊建立與上色分支；其餘棋盤／輸入／狀態程式保留 |
| `prototype/ui/main.gd` | 僅改 `LEGEND_3D` 一行文字，對應新外觀 |
| `prototype/tests/visual_review.gd`（新增） | 真實渲染截圖及節點／材質整合檢查 |
| `prototype/README.md`、`CHANGELOG.md` | 更新使用方式、記錄及驗證結果 |

此資料夾另保存修改前文字與 `changes.patch`，因接手時整個 TriAxis 尚未被 Git 追蹤，供逐項審閱。未 commit、push、reset 或清除既有內容。規則與 AI 檔案內容的修改前後雜湊一致，見 `logic-before.json`。規則書、RULE_DECISIONS、背景 shader、棋盤幾何、相機及點選判定均未修改。

## 實際參數

S = 未展層的相鄰格點距離。沿用現有攝影機，v0.2 建議尺寸統一乘 1.2，以維持正常遊戲距離的可讀性；命中半徑仍是原本的 0.34 S。

| 項目 | 將 | 士 | 炮 | 兵 |
|---|---:|---:|---:|---:|
| 外徑 / S | 0.504 | 0.408 | 0.384 | 0.312 |
| 核心／外徑比 | 0.64 | 0.52 | 0.36 | 1.0 |
| 玉石粗糙度基準 | 0.28 | 0.34 | 0.23 | 0.30 |
| 核心明暗乘數 | 0.90 | 0.72 | 1.00 | 1.00 |
| 玻璃面 opacity 基準 | 0.18 | 0.23 | 0.13 | 無 |
| Fresnel 邊緣 opacity 增量 | 0.36 | 0.43 | 0.28 | 無 |
| 玻璃粗糙度 | 0.12 | 0.18 | 0.09 | 無 |
| 金邊投影半徑／球半徑 | 0.60、0.79 | 0.70 | 0.70 | 無 |
| 金邊徑向寬／球半徑 | 0.052 | 0.068 | 0.028 | 無 |

古金金屬度 0.90、粗糙度約 0.255–0.325，無金邊自發光。使用現有色盤的古金、赤玉與青玉；高對比色與亮度識別模式也經相同材質入口更新。玻璃 opacity 會隨反射與邊緣增厚，整個材質最後乘以原 UI 的淡化值。

玉石以兩次低成本 3D value noise 形成低對比雲紋，沒有 UV 接縫或時間動畫。只有炮的小核心有自發光，中心較亮，無 bloom 仍可辨認。兵使用同一玉石 shader，沒有玻璃、金邊或自發光。

## 材質做法與取捨

使用真實球體及 64 × 32 分段共用幾何。兵一個 mesh，其餘角色為核心加單一外殼兩個 mesh；沒有逐棋子光源、粒子或高成本折射。所有材質獨立，幾何共用。

金邊以球面法線與觀看方向求得投影半徑，建立同心帶；帶內使用金屬材質、輕微氧化深淺及倒角法線。它是全向外觀的材質近似，不是固定平面的真實金屬環，也不使用 billboard 圖片。角色環位於球體外輪廓內，陣營、保護及選取環仍在外側。

核心採 alpha depth prepass，玻璃維持深度測試而不寫入深度，繪製順序在核心之後。玻璃不取用 screen texture、不折射棋盤；天空高光為棋子 shader 內的程序近似，原場景沒有供棋子使用的完整山水環境反射。實作依 [Godot spatial shader 文件](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html) 的法線、材質及透明度介面。

與參考圖的可見差異：玻璃內部較簡單，沒有參考圖的多重反射、焦散及山水倒影；亮色背景下外殼仍有較平整的透明輪廓感。金邊更規整，氧化紋理較細微。玉石紋理刻意較淡，確保縮小後仍容易識別陣營。後續可優先調整玻璃邊緣反射及古金粗糙度，再評估環境反射需求。

## 驗證

環境：Windows ARM64、Godot `4.8.stable.official.6b1d9928d`、Compatibility / OpenGL 4.6、Mesa D3D12、Qualcomm Adreno X1-85。使用原專案的渲染與曝光設定。

```text
godot --headless --path TriAxis/prototype --script res://tests/run_tests.gd
godot --path TriAxis/prototype --script res://tests/ui_smoke.gd -- <output_directory>
godot --path TriAxis/prototype --script res://tests/visual_review.gd -- <output_directory>
```

- 修改前／後規則及 AI：67 tests, 67 passed, 0 failed；程序 exit 0。日誌：`baseline-rules.log`、`updated-rules.log`。
- 修改前／後既有 UI smoke：27/27 格點可選；真實點擊成功落子；雙人測試局 113 步完成；電腦對局完成且 `bot_failed=false`；包括任命、競標、吃子、王座提示及 2D 切換。日誌：`baseline-ui.log`、`updated-ui.log`。
- 視覺整合檢查：0 failures、exit 0；27 個節點座標及分層點選、核心／外殼淡化至 0.12 及還原 1.0、材質獨立及幾何共用。日誌：`visual-review.log`。
- 已檢視等角、側視、俯視、仰視、雙陣營角色、灰階、高對比、狀態環及對局截圖；所檢視畫面沒有核心消失或明顯球殼穿插，金邊仍有同心輪廓。這不代表已涵蓋所有相機角度及透明重疊排列。
- 規則測試在受限環境出現 Windows root certificate store 讀取錯誤，但測試執行完畢且全數通過；GUI 渲染日誌沒有 script/shader error。

未驗證：觸控實機、其他 GPU／Godot 4.5、正式 FPS 與低階硬體預算、長時間連續繞視的閃爍。沒有新增獨立畫質選單；Compatibility、無 bloom、降低動態下均保留角色輪廓。原有全部文字與外圈在密集棋局中的重疊仍可能發生，本次未重做 HUD。
