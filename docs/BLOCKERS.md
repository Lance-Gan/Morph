# 外部阻塞与验收边界

本轮核心路径已通过。可选实机覆盖缺少第二台显示器、Intel Mac 与旧版系统。本轮未切换全局辅助功能设置；这些专项的实测范围见 TESTING。

## 2026-11-22 GitHub 传输（首次推送已恢复）

身份与所有者均为 Lance-Gan，GitHub REST API 返回仓库 Morph 为 private，首次推送前分支列表为空。默认 HTTPS 推送等待过久，12 秒低速阈值的尝试超时。匿名探测在官方 Git 服务地址收到 401，说明地址可达且需要认证。一次性使用 HTTP/1.1、20 秒低速超时、gh 凭据助手后普通 push 退出 0；只读 REST ref 回查开发分支为 `9e920fce86615539ee5d6f91e869ca704137a481`。未调整全局 Git 配置，无需用户处理。后续远程里程碑见 STATUS。

T02 时 Git HTTPS 出现一次 75 秒连接超时和一次低速中断，远程仍指向 T01。对同一 Git 服务端点做匿名地址族比较，IPv4 在 5 秒内未连接，IPv6 在 0.41 秒收到预期的 HTTP 401。通过临时 `git -c http.version=HTTP/1.1 push -6` 与 gh 凭据助手，T02、T03 分别快进成功，逐次 API 回读一致。全程使用同一官方 HTTPS remote。
