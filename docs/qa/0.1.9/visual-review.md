# 字体导入视觉与设备验收

主代理使用生产 APK 的 Android 系统文件选择器，亲自检查了以下截图；文件路径均相对于本目录。没有让子代理代做画面判断。

## 手机最终包

最终 APK 的 SHA-256 与 `../../releases/0.1.9.md` 一致。模拟器 Android 35，1080×2400，density 420，系统字号 1.0。

| 截图 | 实际检查 |
| --- | --- |
| `system-picker-phone-final/01-default-fonts.png` | 界面默认预览与系统无衬线一致，阅读默认预览使用霞鹜新致宋；两项区别明确。说明文字自然换行，导入按钮、恢复默认和加密章节说明都在安全区内。 |
| `system-picker-phone-final/03-separate-cjk-fonts.png` | 全局楷体改变标题、标签与按钮，阅读等线预览保持独立字形。两套字体名称正确，中文和拉丁文字完整，Material Icons 未被替换。 |
| `system-picker-phone-final/06-after-process-restart-without-original-files.png` | 移走 Download 原字体后强制停止并重启应用，两套名称与字形仍然一致，证明使用内部副本。 |
| `system-picker-phone-final/08-reset-both.png` | 两项恢复默认，界面回到系统默认预览，阅读回到内置字体，完成反馈可见；按钮与文字没有截断。 |

手机 `system-picker-phone-final/checks.json` 共 9 项全部通过，包括真实 TTF／OTF 选择、取消、损坏文件拒绝、重启恢复和独立重置。此流程使用生产数据库与真正 DocumentsUI，没有选择器或存储 mock。

## 平板

平板先用 1920×1358、density 240 的 Android 35 视口执行，`system-picker-final/checks.json` 9 项全通过。亲自检查 `02-ui-kai.png`、`03-separate-cjk-fonts.png`、`05-otf-latin-and-cjk-fallback.png`、`06-after-process-restart-without-original-files.png`、`07-reset-ui-only.png`：两项字形独立、中文回退正常、重启前后一致，恢复 UI 字体不改变阅读预览。宽屏卡片内文字与按钮没有越界。

平板最初默认 UI 预览额外指定了阅读字体作为 CJK 回退，和系统界面默认字形不一致；已修正并重建最终包，在上述手机最终截图确认。平板导入路径与后端不变。不要把最初 `01-default-fonts.png` 当作最终默认预览。

## 阅读与翻页

`font-device-verified.log` 是生产阅读器整合测试最终通过记录：中文 TTF 改变正文分页，界面字体变化不重新分页；字符锚点和全文连续性保持，正文真实渲染边界不溢出；OTF 缺少中文时采用内置 CJK 回退；原生双页曲面前进与后退均成功。

整合测试替换系统选择器输入和属性读写以便断言，真实 FontLoader、正文分页、ReaderPage 与 PageCurlView 均执行生产代码。系统选择器与持久化另由以上正式 APK 流程验证。未重新测试受限书源 API，也未用模拟器声称达到 120 Hz 真机帧率。

此前失败日志和截图保留供追查，验收以 `font-device-verified.log`、`system-picker-final/checks.json` 和 `system-picker-phone-final/checks.json` 为准。结束时模拟器恢复原分辨率／密度／系统字号，正式包保留安装，字体设置恢复默认；没有卸载、清空应用数据或递归删除文件。
