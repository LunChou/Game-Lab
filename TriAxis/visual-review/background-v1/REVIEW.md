# 360° 山水背景升級

2026-12-24。依使用者本次要求，保留原有環繞及連續背景，參考 `ChatGPT Image Dec 24, 2026, 03_57_36 PM.png` 的天空、山壁、瀑布與湖面質感。

## 實機畫面

- [預設視角](current/01_default.png)、[等角](current/02_isometric.png)、[修改前等角](before/01_isometric.png)。
- [東側山谷](current/03_east.png)、[南側瀑布](current/04_south.png)、[西側](current/05_west.png)。
- [仰視天空](current/06_upward.png)、[俯視湖面](current/07_downward.png)、[接縫方向](current/08_texture_seam.png)。
- [極端仰視](current/09_zenith.png)、[極端俯視](current/10_nadir.png)、[高對比](current/11_high_contrast.png)。
- [真實對局](gameplay/6_combat_selected.png)、[任命](gameplay/3_appointing.png)、[2D 切換](gameplay/9_end_2d.png)。

棋盤展示使用純顯示測試資料，不代表合法棋局；`gameplay` 則是既有 UI 測試操作的真實對局。

## 實作

原本的程序噪聲山形改為 ImageGen 製作的 2:1 環景。最終資產為 [sovereign_valley_v2.png](../../prototype/assets/environment/sovereign_valley_v2.png)，1774×887，保留初稿 v1。使用內建生成工具，未使用外部圖庫；[完整生成提示與實際輸出限制](PROMPTS.md)。

背景依觀看的世界方向取樣，保留水平 360° 環繞。鏡頭、棋盤、棋子材質、燈光與規則皆沿用原實作。左右接縫採 3.5% 範圍的對稱混合，上下極點淡化到單一色彩，避免環景紋理擠成尖點。預設俯視鏡頭的緯度映射使用保留兩極的連續變形，使常用角度能看見山谷而不只剩水面。

湖面以小幅 UV 波紋表現微動；瀑布僅在指定區域中的淡色低飽和像素加入流動亮度，山壁座標不動。地平線有低幅度薄霧變化。「減少動態」會停用這些時間效果。高對比模式壓暗背景，棋盤後方另有淡霧降對比，避免近景山壁爭奪注意力。

這是球面遠景，不是可自由飛入的三維地形。沒有真實地形視差、動態水面幾何或物理倒影。生成圖不是嚴格校正的攝影全景，垂直映射也會讓岸線帶有弧度；目前取捨以常用遊戲角度及連續環繞為主。

## 可調參數

集中於 `prototype/ui/valley_sky.gdshader`：

| 參數 | 目前值 | 用途 |
|---|---:|---|
| `yaw_turns` | 0.40 | 環景方位，讓預設鏡頭朝向較空曠的山谷 |
| `horizon_drop` | 0.42 | 保留兩極的垂直映射，調整常用俯視角的山水構圖 |
| `board_clearance` | 0.22 | 棋盤後方的中央淡霧降對比 |
| `anim_speed` | 0 或 1 | 沿用減少動態設定 |
| `accessibility_contrast` | 0 或 1 | 沿用高對比設定，降低背景亮度 |
| `calm` | 0 | 保留可選的全景淡化介面，目前沒有額外遊戲狀態控制 |

湖面 UV 微動幅度 0.00065；瀑布亮度變化最高約 0.022，均乘以動畫開關。沒有新增逐物件光源、體積霧或粒子。未進行正式 FPS 評測，不宣稱所有硬體效能已通過。

## 修改檔案

- `prototype/ui/valley_sky.gdshader`：環景取樣、連續映射、細微動態及可讀性處理。
- `prototype/ui/board3d.gd`：新增環景 preload、材質貼圖設定及高對比參數，共三處功能連接；另更新說明註解。
- `prototype/assets/environment/`：兩張生成素材與來源說明。
- `prototype/tests/background_review.gd`：重用既有展示場景，測試背景整圈、接縫及降低動態。
- `prototype/README.md`、`CHANGELOG.md`：使用及改動記錄。

修改前文字、生成提示、日誌及 `changes.patch` 保存在本資料夾。未修改規則、AI、棋子 shader 或 2D UI。未 commit 或 push。

## 驗證結果

Godot 4.8 stable，Windows ARM64，Compatibility / OpenGL 4.6（Mesa D3D12 / Adreno X1-85）。

```text
godot --path TriAxis/prototype --script res://tests/background_review.gd -- <output_directory>
godot --path TriAxis/prototype --script res://tests/ui_smoke.gd -- <output_directory>
```

- 背景檢查：**0 failures，exit 0**。
- 0° 與 360° 的 240 個取樣像素：最大 RGB 差 **0.0**。
- atan 邊界及貼圖接縫（yaw 0°／216°）兩側 ±0.02° 中心像素色差：最終均為 **0.0**。
- 減少動態後跨 15 個畫格的背景取樣相同；這是針對本測試視角的抽樣驗證，非所有像素及視角的數學保證。
- UI smoke：**27/27 格點可選**，真實點擊成功落子；雙人局 113 步完成；電腦局以和局完成，`bot_failed=false`；包括任命、競標、吃子、王座提示與 2D 切換，exit 0。
- 實際檢視預設、等角、瀑布方向、接縫與仰視畫面。接縫混合區仍可能有局部景物重影；沒有將像素色差測試當作「所有方向絕對無痕」的證明。
- 最終渲染及 UI 日誌無 script/shader error。Headless 素材匯入仍有既存 Windows certificate store 讀取訊息，但完成匯入。

素材雖要求較高解析度，工具實際輸出仍為 1774×887，未標示成 4K。大視窗或窄視角時山壁、植被仍偏柔。下一輪若要接近參考圖的清晰度，主要限制是環景素材解析度；另可再調整岸線弧度及個別瀑布區域。觸控、其他 GPU、長時間連續繞視與正式效能預算尚未驗證。
