# 并舟 / PairDeck for iPad

一个非官方的 LiveContainer + SideStore 中文工作区。版本 **0.1.0 预览版**，不是新的签名服务，不提供开发者证书。这个仓库只含开放的改动、测试、许可和可复现上游选择的构建脚本。不会上传用户日志或设备文件。

### 先用双窗

在应用页轻点「并排」，选两个不同应用，或同一应用的两个**不同**容器。要再次快速打开，可以勾选「成功后固定为常用组合」，长按「并排」调用。已隐藏或锁定的应用不进入组合列表，不会自动迁移私有数据。不要为测试卸载原有应用。

- 虚拟窗口：顺序启动，确认两个容器都在运行后再排列。宽屏左右、窄屏上下；已有窗口会优先复用。旋转或手动拖乱窗口后可再点同一组合重新排列。
- 系统窗口：需要支持多窗口的 iPadOS 16.1+，由 iPadOS 安排位置。两个窗口使用独立的启动回调。不会强制后台保活。
- 需要 iPadOS 16+ 和 LiveProcess 扩展。经典模式、部分要求 JIT 的应用、受应用自身限制或内存不足的情况可能无法并排。第二个失败不主动关闭第一个。
- 组合仅指容器内应用，不会把系统安装的 App 转移进来。同一应用分身需要提前建好两个容器；不承诺应用服务允许同时登录。

### 再看刷新

听诊器入口显示宿主内的 LiveProcess、SideStore 和 Wi-Fi 路径。它**不把网络正常当成配对通过**。在 SideStore 的 Health Check 中确认 Device Reachable 和 Pairing。查错支持 1414、1006、1012、1004、27、503 等。遇到异常先查看错误域，不要直接撤销证书或清空配对。

在 iPadOS 17+，确认后可以调用内置 SideStore 的 Refresh All。宿主快捷指令与该入口共用防重复、回执缓存和超时逻辑。仅存本机时间、状态和问题类别；不记录原始错误。超时不自动重签。收到成功回执也请去 My Apps 核实实际到期时间。SideStore 内手动刷新不在此记录范围内。此项目不更改 Apple 配额、证书要求、系统调度或 VPN。

### 安装边界

构建产物需要机主自己使用开发者账户签装。保留所有扩展。应用标识与上游一致，**不是安全的并存包**。签装前请先备份容器数据，核对原团队、签装后的应用标识和应用组。若需要移除原应用、吊销证书或修改配对，请先停下评估。不能依赖降级来恢复已变更的数据。建议先用非关键环境验收。

### 构建与测试

仅手动运行 Actions → PairDeck iPad；工作流限定公开仓库 main 和标准 xcode-27 环境，无需 Apple 账户或私钥，不执行发布。请检查当前 GitHub 计费规则后自行决定。或在 macOS + Xcode 27.2、Python 3.10+、Node、Git、ldid 上，使用全新的临时目录：

~~~sh
git clone --no-checkout https://github.com/LiveContainer/LiveContainer.git upstream
git -C upstream checkout --detach 527ea7ec64b4a2ac9de4016cc7d20969a32e81f1
git -C upstream submodule update --init --recursive
python3 tools/stage.py stage upstream
swiftc -swift-version 5 Sources/PairDeckCore.swift Tests/PairDeckTests.swift -o /tmp/PairDeck-tests
/tmp/PairDeck-tests
python3 tools/stage.py assets upstream
(
  set -e
  cd upstream
  export scheme=LiveContainer archive_path=archive
  xcodebuild archive -archivePath "$archive_path" -scheme "$scheme" -project LiveContainer.xcodeproj -sdk iphoneos -arch arm64 -configuration Release -destination 'generic/platform=iOS'
  bash pairdeck-package.sh
)
python3 tools/verify.py upstream/LiveContainer+SideStore.ipa
~~~

不要在自己的开发工作区上执行 stage，使用新的临时检出。若上游移动 nightly 并移除了固定资产，构建会终止而不是静默更换二进制。测试覆盖布局、容器标识、回调竞态、超时与错误分类；编译通过不等于在真机上运行通过。无账号、无设备、无 Apple 签名的构建检查不验证 iPadOS 的窗口调度、配对或者应用兼容性。

### 上游和许可

- [LiveContainer 的确切源码](https://github.com/LiveContainer/LiveContainer/tree/527ea7ec64b4a2ac9de4016cc7d20969a32e81f1) · [合并版安装说明](https://livecontainer.github.io/docs/installation/lc_sidestore) · [多任务](https://livecontainer.github.io/docs/guides/multitask)
- [内置 SideStore 的确切源码](https://github.com/LiveContainer/SideStore/tree/41ced8cb3cad5d4499017b536a99a86bd9a80a9b) · [常见错误码](https://docs.sidestore.io/docs/troubleshooting/error-codes.html)
- 许可证为 [AGPL-3.0](LICENSE)。依赖和本版更改见 [NOTICE.md](NOTICE.md)。请先审阅代码再运行。项目与上游团队无隶属或背书关系。
