# reelcore-bili-bin

reelcore-bili 的**预编译二进制**分发仓库。

- 本仓库不含任何源码，只有构建产物
- 源码在私有仓库，仅组织成员可见
- 安装脚本从这里匿名下载，无需任何 token

## 下载

```bash
# linux amd64
curl -fL -o bili https://github.com/ReelCoreHQ/reelcore-bili-bin/releases/latest/download/bili-linux-amd64
chmod +x bili && ./bili version

# linux arm64
curl -fL -o bili https://github.com/ReelCoreHQ/reelcore-bili-bin/releases/latest/download/bili-linux-arm64
```

## 一键安装（境外下载端）

```bash
curl -fsSL https://raw.githubusercontent.com/ReelCoreHQ/reelcore-bili-bin/main/install-agent.sh | sudo sh
```
