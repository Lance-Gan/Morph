# 外部阻塞与验收边界

本轮核心路径已通过。可选实机覆盖缺少第二台显示器、Intel Mac 与旧版系统。本轮未切换全局辅助功能设置；这些专项的实测范围见 TESTING。

## 2026-11-22 GitHub 传输（首次推送已恢复）

身份与所有者均为 Lance-Gan，GitHub REST API 返回仓库 Morph 为 private，首次推送前分支列表为空。默认 HTTPS 推送等待过久，12 秒低速阈值的尝试超时。匿名探测在官方 Git 服务地址收到 401，说明地址可达且需要认证。一次性使用 HTTP/1.1、20 秒低速超时、gh 凭据助手后普通 push 退出 0；只读 REST ref 回查开发分支为 `9e920fce86615539ee5d6f91e869ca704137a481`。未调整全局 Git 配置，无需用户处理。后续远程里程碑见 STATUS。

T02 时 Git HTTPS 出现一次 75 秒连接超时和一次低速中断，远程仍指向 T01。对同一 Git 服务端点做匿名地址族比较，IPv4 在 5 秒内未连接，IPv6 在 0.41 秒收到预期的 HTTP 401。通过临时 `git -c http.version=HTTP/1.1 push -6` 与 gh 凭据助手，T02、T03 分别快进成功，逐次 API 回读一致。全程使用同一官方 HTTPS remote。

T04（0a1ed2f）提交后再次遇到 Git 传输间歇性中断。三次普通 push 分别在 25 秒低速阈值、75 秒建立 TCP 连接、60 秒总超时后退出。最后一次对刚返回 HTTPS 401 的 github.com 端点使用临时 8 MiB POST 缓冲且保留 TLS 校验。此时 REST 实查远端仍为 T03 的 2ba573a60ecd0c7968784339b920b919ade7df2f。最新同步结果以 STATUS 或交付说明的远端 SHA 为准。恢复时确认同一远端仍为 PRIVATE、分支可快进，再执行普通推送。

同日恢复：最终普通 push 退出 0，远程从 2ba573a 快进到 ea2391a，包含 T04 全部源码与验收记录。已通过 GitHub REST 核对完整 SHA，见 STATUS。当前没有 GitHub 人工阻塞。

## v3 transport record
The first push of the English v3 baseline documentation timed out on Git HTTPS. The verified T04 baseline was already present at the same SHA on both sides. Local development continued; see STATUS for the latest independently checked remote tip.

The first T05 and petal checkpoints were subsequently confirmed at the private remote. The first T06 transport attempt timed out. Independent anonymous probes of the same official endpoint returned HTTP 401 over the reachable address family and timed out over the other. Retried the normal Git operation with a command-scoped address-family choice. See STATUS for the verified tip.

The system did not grant accessibility API access to the isolated XCTest process. The existing native desktop controller could inspect Morph and Keynote controls. Global VoiceOver speech, physical dual displays, older macOS and Intel hardware were not available in this session. [Coverage and next steps](ROADMAP.md)
