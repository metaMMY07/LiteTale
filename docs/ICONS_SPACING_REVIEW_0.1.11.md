# 图标色板与「我的」页间距复核 0.1.11

本次把五种非 iris 色板改为从对应尺寸的 iris PNG 直接配色，并调整「我的」页条目间距和宽屏布局。实现位于 [图标生成脚本](../tools/generate_litetale_icons.py)、[我的页面](../lib/pages/home/more_page.dart) 和 [定向布局测试](../test/more_page_layout_test.dart)。

## 图标

蓝、玫瑰、杏橙、湖水青、森林绿的自适应前景、legacy 图标、预览和五种密度图均直接读取各自类型与尺寸的 iris PNG。生成过程不绘制图形、不缩放、不移动图形；前景 alpha 逐像素保持不变。legacy 与预览分别从自己的 iris 文件配色，密度图也分别从相同密度的 iris 图配色。

紫色母版文件在生成前后的 SHA-256 相同：

| iris 资产 | SHA-256 |
| --- | --- |
| `android/app/src/main/res/drawable-nodpi/launcher_foreground_iris.png` | `38EA98097DBC8E84CBC6CA97F8CE85B8DD20C594F163C4BC420FDA170652E9E0` |
| `android/app/src/main/res/drawable-nodpi/launcher_legacy_iris.png` | `30C62B4B2B98A2E96BF5FDDDA117D54676628B554310ABC6EB5FC30F699F2C6A` |
| `assets/icon_previews/iris.png` | `A88A3617D611F6F63F58DAE597E14D826FC0A051D0D30F6F8BA4BF02CC3ADCC0` |

程序检查通过：五个非 iris 前景的 alpha 数据都与 iris 完全一致；前景尺寸为 432×432；legacy、预览和各密度图的尺寸逐一与对应 iris 源图相同；每个 RGB 图的四角像素都等于该色板的背景色。色板预览见 [icon-colorways.png](qa/0.1.11/icon-colorways.png)。这里记录的是像素结构检查，视觉验收由用户完成。

生成的资源包括：

- `android/app/src/main/res/drawable-nodpi/launcher_{foreground,legacy}_{blue,rose,orange,teal,green}.png`
- `assets/icon_previews/{blue,rose,orange,teal,green}.png`
- `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_{blue,rose,orange,teal,green}.png`
- `android/app/src/main/res/values/colors.xml` 中对应色板的 launcher 背景色

## 「我的」页

六个入口现在共用一张卡片，每行使用统一的 84 dp 最小高度、16 dp 上下内边距和一致的图标、文字、箭头间隔；来源与账号行后紧接设置行，仅保留与其他条目相同的分隔线。标题与说明可随屏幕宽度和系统字号换行，列表允许纵向滚动。手机边距为 20 dp，宽屏为 32 dp，内容最大宽度为 720 dp。

## 检查结果

- `python tools/generate_litetale_icons.py`：成功生成六种色板及预览图。
- 图标尺寸、四角背景与前景 alpha 检查：通过。
- `flutter analyze lib/pages/home/more_page.dart test/more_page_layout_test.dart`：无问题。
- `flutter test test/more_page_layout_test.dart`：3 个视口通过（320×640 / 1.8 倍字号、390×844、1024×900）。
- 本次未构建 APK，也未操作设备。色板截图等待用户视觉检查。

## 主代理整合验收（2026-10-03）

以上“未构建/等待视觉检查”描述子任务提交时的状态。主代理随后完成 0.1.11 正式 APK 构建、签名/版本/ABI/16 KB 检查和保留数据的覆盖安装；`build/repair-0.1.11-asset-check.log` 还核对了紫色 foreground 与 legacy 和 0.1.10 正式 APK 的像素相同。

主代理已亲自查看 `icon-colorways.png`、`final-icons-phone-light-visible.png` 和 `final-icons-tablet-light-complete.png`：六色的完整轮廓、大小和位置一致，下方两个角完整。手机和平板的“我的”页在深浅色模式下也已亲自检查，来源与账号到设置的间距与其他行一致。详细截图、设备范围和正式包校验值见 [设备记录](qa/0.1.11/device-checks.md)。
