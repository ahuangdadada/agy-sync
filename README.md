# Antigravity 规则与技能跨设备同步仓库

用于通过**私有 Git 仓库**在多台设备间同步 Antigravity 的全局规则（Rules）与全局技能（Skills），同时跳过本机专属配置（如 `config.json`、`mcp_config.json`、缓存和对话记录）。

## 同步范围

| 仓库目录 | 对应本机路径 | 说明 |
| :--- | :--- | :--- |
| `root/GEMINI.md`, `root/AGENTS.md` | `~/.gemini/{GEMINI.md,AGENTS.md}` | 全局独立规则文件 |
| `config/GEMINI.md`, `config/AGENTS.md` | `~/.gemini/config/{GEMINI.md,AGENTS.md}` | 全局配置目录规则文件 |
| `config/rules/` | `~/.gemini/config/rules/` | 全局模块化规则（`*.md`） |
| `config/skills/` | `~/.gemini/config/skills/` | 全局技能（`<name>/SKILL.md`） |
| `config/plugins/` | `~/.gemini/config/plugins/` | 全局已安装插件（含插件内技能与配置） |
| `legacy/`（按需） | `~/.gemini/antigravity/{skills,global_workflows}/` | 兼容旧版 IDE 路径 |

## 首次配置流程

### 第 1 步：创建空的私有 Git 仓库
在 GitHub / Gitee / GitLab 新建一个**私有仓库**（例如 `agy-sync`，不要勾选自动生成 README）。

### 第 2 步：在当前这台 Mac 绑定并推送框架
```bash
cd /Users/junhuang/.gemini/antigravity/scratch/agy-sync
./sync.sh init <你的私有仓库URL>
```

### 第 3 步：在另一台（已有规则和技能的）电脑上拉取并上传
- **macOS / Linux**：
  ```bash
  git clone <你的私有仓库URL> ~/agy-sync
  cd ~/agy-sync
  ./sync.sh status
  ./sync.sh push "首次上传旧电脑规则和技能"
  ```
- **Windows (PowerShell)**：
  ```powershell
  git clone <你的私有仓库URL> $HOME\agy-sync
  cd $HOME\agy-sync
  .\sync.ps1 status
  .\sync.ps1 push "首次上传旧电脑规则和技能"
  ```

### 第 4 步：回到这台 Mac 拉取同步
```bash
cd /Users/junhuang/.gemini/antigravity/scratch/agy-sync
./sync.sh pull
```

## 日常使用

- **修改完规则或技能后（推送）**：`./sync.sh push`（Windows：`.\sync.ps1 push`）
- **换到另一台电脑开始工作前（拉取）**：`./sync.sh pull`（Windows：`.\sync.ps1 pull`，拉取前会自动备份本地旧文件到 `~/.gemini/.sync-backup-*`）
- **查看当前状态**：`./sync.sh status`
