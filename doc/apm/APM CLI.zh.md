# APM CLI 参考与 Return Code 规范（桥接件对接）

基线版本：APM 2.1.0~beta2 入口路径：`/usr/bin/apm`（软链至 `/usr/libexec/apm/apm-main`）

## 1. 全局退出码（Return Code）总览

APM 的包管理与查询子命令本身不做细粒度错误码拆分，除信号中断和容器透传外，失败统一返回 `1`。桥接件需要结合 `stderr` 日志判断具体失败原因。

| **Return Code** | **适用范围** | **含义说明** |
| --- | --- | --- |
| `0` | 全部子命令 | 执行成功。注：`upgrade` 无可升级包、`autoremove` 无孤儿包、`clean` 缓存为空、`list`/`search` 无匹配项时同样返回 `0`。 |
| `1` | 全部子命令 | 通用失败：参数或选项错误、未知子命令、缺少 root 权限、写锁等待超时、网络/索引更新失败、GPG 验签或 SHA256/Size 校验失败、依赖解析失败、越界路径被拒、磁盘空间不足、安装事务回滚失败、交互确认 `[Y/n]` 取消或 stdin EOF、包未找到（`show`/`remove`）、overlayfs 挂载失败（`run`）。 |
| `130` | `install`、`reinstall`、`upgrade`、`download`、`run`、`sandbox-run`、`bwrap-run` | 进程收到 `SIGINT`（Ctrl+C）中断并完成现场清理后退出。 |
| `143` | 进度条显示期间及 `run` 系列命令 | 进程收到 `SIGTERM` 或 `SIGHUP`（注册了清理 trap 的阶段）终止并恢复光标或清理 overlay 挂载后退出。 |
| `0 ~ 255`（透传） | `run`、`launch`、`sandbox-run`、`bwrap-run` | 成功进入容器或调用启动器后，原样透传容器内程序或 `amber-pm-app-launcher` 的退出码（例如 `126` 不可执行、`127` 命令不存在等）。 |

---

## 2. 包管理写操作（需 root 权限 + 并发排他锁）

以下指令均会检查 root 权限（设置 `APM_ROOT` 测试目录时除外），并对 `$APM_STATE_DIR/.lock` 获取 `flock` 排他写锁。默认无限等待锁；设置 `APM_LOCK_TIMEOUT=<秒>` 超时后会直接返回 `1`。

### 2.1 `apm update`

- 用法：`apm update`
- 权限与锁：需要 root，拿写锁
- 交互：无
- 说明：强制刷新 `aptss.list`、`apt-fast.conf`、`InRelease`（GPG 验签）及 `Packages`（SHA256 校验）。不接受任何额外选项。
- Return Code：
    - `0`：索引刷新并校验成功（`aptss.list` / `apt-fast.conf` 拉取失败但沿用旧配置完成索引更新时仍返回 `0`，仅在 `stderr` 打警告）。
    - `1`：非 root、写锁超时、无法确定仓库地址、`InRelease`/`Release.gpg` 验签失败（且未设 `APM_INSECURE=1`）、`Packages` 下载或 SHA256 校验失败、解压或写入索引目录失败。

### 2.2 `apm install` / `apm reinstall`

- 用法：
    - `apm install [-y|--yes] [--auto] [--reinstall] [--force-outside-paths|--force] [--] <target>...`
    - `apm reinstall [同 install 选项] <target>...`
- 权限与锁：需要 root，拿写锁
- 交互：未传 `-y`/`--yes` 且存在变更或本地 `.deb` 时，会向 `stderr` 输出计划并在 `stdin` 读 `[Y/n]`。
- 说明：`<target>` 支持 `pkg`、`pkg=version`、通配符 `* ? []` 及本地 `.deb` 文件路径；`reinstall` 等价于 `install --reinstall`。安装前会先回滚断电遗留事务，若本地索引过期且未设 `APM_NO_AUTO_UPDATE=1` 会隐式尝试刷新一次（自动刷新失败仅告警，沿用旧索引）。
- Return Code：
    - `0`：全部目标安装/升级/重装成功（或目标均已是最新版本无需操作）。
    - `1`：缺少目标、未知选项、非 root、写锁超时、通配符无匹配、指定 `pkg=ver` 不存在、未知包名、依赖解析失败、用户拒绝确认或 `stdin` 为 EOF（非 TTY 桥接未传 `-y` 时必现）、本地 `.deb` 解析失败、越界路径被拒（未加 `--force-outside-paths`）、磁盘空间不足、预下载阶段任一包失败（此时不会写入系统）、或单包安装事务失败（已回滚并继续其余目标，最终返回 `1`）。
    - `130`：预下载或安装循环过程中收到 `SIGINT` 中断。

### 2.3 `apm remove` / `apm purge`

- 用法：`apm remove [-y|--yes] [--force] [--] <pkg|glob>...`（`purge` 为完全等价别名）
- 权限与锁：需要 root，拿写锁
- 交互：未传 `-y`/`--yes` 且未传 `--force` 时，打印将卸载的依赖闭包顺序并等待 `[Y/n]`。
- 说明：计算反向依赖闭包并按“依赖方先删”顺序卸载，清理对应 `/var/lib/apm/<pkg>`、数据库记录及各用户 `~/.apm/<pkg>`。
- Return Code：
    - `0`：全部包（含残留目录）卸载完成。
    - `1`：缺少包名、未知选项、非 root、写锁超时、通配符无匹配、指定的非通配符包既未安装也无残留目录、用户取消或 `stdin` EOF、卸载过程中任一包失败。

### 2.4 `apm autoremove` / `apm autopurge`

- 用法：`apm autoremove [-y|--yes] [--bases] [--force] [<pkg|glob>...]`（`autopurge` 为等价别名）
- 权限与锁：需要 root，拿写锁
- 交互：无 `--bases` 时无交互；带 `--bases` 且存在无引用 base 环境且未传 `-y` 时，会等待 `[Y/n]` 确认。
- 说明：先卸载命令行显式指定的包（若有），再迭代删除不再被依赖的 `Auto=1` 包；仅在显式传 `--bases` 时删除无引用的手动安装 base（`Auto=0`）。
- Return Code：
    - `0`：清理完成（包括没有可清理包的情况）。
    - `1`：未知选项、非 root、写锁超时、通配符无匹配、带 `--bases` 时用户取消或 `stdin` EOF、删除过程中出现失败。

### 2.5 `apm upgrade` / `apm full-upgrade` / `apm dist-upgrade`

- 用法：`apm upgrade [-y|--yes] [<pkg|glob>...]`
- 权限与锁：需要 root，拿写锁
- 交互：无交互（`-y`/`--yes` 仅为兼容参数，不会询问确认）。除 `-y`/`--yes` 外其余参数全部视为包名或通配符。
- 说明：不传包名时升级所有非 `Held=1` 的可升级包；传包名时仅在已安装包中匹配。
- Return Code：
    - `0`：全部升级成功，或当前没有可升级包。
    - `1`：非 root、写锁超时、通配符无匹配、依赖解析失败、预下载阶段失败（未改动任何包）、或升级循环中任一包失败。
    - `130`：下载或升级过程中收到 `SIGINT` 中断。

### 2.6 `apm hold` / `apm unhold`

- 用法：
    - `apm hold <pkg|glob>...`
    - `apm unhold <pkg|glob>...`
- 权限与锁：需要 root，拿写锁
- 交互：无（不解析 `-y` 等选项）。
- Return Code：
    - `0`：全部目标包的 `Held` 标志更新成功（`1` 或 `0`）。
    - `1`：非 root、写锁超时、通配符无匹配、或至少有一个目标包未安装。

### 2.7 `apm clean`

- 用法：`apm clean`
- 权限与锁：需要 root，拿写锁
- 交互：无
- 说明：先执行 `apm_txn_recover` 清理中断事务残留，再删除 `$APM_CACHE_DIR/*.deb`。
- Return Code：
    - `0`：清理完成（缓存本为空也返回 `0`）。
    - `1`：非 root、写锁超时。

### 2.8 `apm ssinstall`

- 用法：`apm ssinstall [--force-outside-paths|--force] <local.deb>...`
- 权限与锁：需要 root，拿写锁
- 交互：无。注意：`ssinstall` 不接受 `-y`/`--yes`，传入会报错退出。
- 说明：星火商店等外部安装器合规提权入口。只接受本地 `.deb` 文件路径；先拷贝至 `$APM_STATE_DIR/.ssinstall.*`（`0700` 目录/`0600` 文件）防 TOCTOU，再比对仓库索引 `Size` 与 `SHA256`（失败时自动刷新一次索引重试，仍失败则拒装），依赖可从仓库在线补齐。
- Return Code：
    - `0`：全部本地包校验通过且安装成功。
    - `1`：缺少参数、传了未知选项（含 `-y`）、非 root、写锁超时、参数非 `.deb` 文件或不存在、无法创建 staging 副本、仓库索引匹配或 Size/SHA256 校验失败、无法读取包名、依赖安装失败或 deb 事务安装失败。

### 2.9 `apm ssaudit`

- 用法：`apm ssaudit [--force-outside-paths|--force] <local.deb>...`
- 权限与锁：需要 root，拿写锁
- 交互：无。同样不接受 `-y`/`--yes`。
- 说明：本地包强制安装入口；流程与 `ssinstall` 相同，但仓库索引校验失败时只输出 `WARN` 后继续安装。
- Return Code：
    - `0`：安装完成。
    - `1`：缺少参数、未知选项（含 `-y`）、非 root、写锁超时、非 `.deb` 文件、无法创建 staging 副本、无法读取包名、依赖安装失败或 deb 事务安装失败。

### 2.10 `apm migrate`

- 用法：`apm migrate [--dry-run] [-y|--yes]`
- 权限与锁：需要 root，拿写锁
- 交互：无
- 说明：将 1.3.x 旧管理环境（`ace-env/var/lib/apm`）迁移到原生布局，并接管 `/var/lib/apm/` 下有 `info` 或 `files` 但缺少数据库的包；仅当全部迁移无失败时删除旧管理环境。
- Return Code：
    - `0`：全部迁移/接管成功（或 `--dry-run` 试运行结束）。
    - `1`：未知选项、非 root、写锁超时、或迁移过程中至少一个包移动/复制失败。

---

## 3. 只读查询与下载命令（无需 root，不拿写锁）

### 3.1 `apm list`

- 用法：`apm list [--installed|--upgradable|--manual-installed|--all|--all-versions|-a]`
- 交互：无
- Return Code：
    - `0`：正常列出（含 `--help`、无本地索引降级仅列已安装、以及结果为空的情况）。
    - `1`：传入未知选项。

### 3.2 `apm search`

- 用法：`apm search <keyword>...`
- 交互：无
- Return Code：
    - `0`：搜索执行完成（无匹配包时也返回 `0`）。
    - `1`：未提供任何关键词。

### 3.3 `apm show`

- 用法：`apm show <pkg|glob>...`
- 交互：无
- Return Code：
    - `0`：全部匹配包均输出完毕。
    - `1`：未指定包名、通配符无匹配、或指定包既不在仓库索引中也不在已安装数据库中。

### 3.4 `apm policy` / `apm depends` / `apm rdepends`

- 用法：
    - `apm policy <pkg|glob>...`
    - `apm depends <pkg|glob>...`
    - `apm rdepends <pkg|glob>...`
- 交互：无
- Return Code：
    - `0`：查询完成。注意：若传入精确包名（不含通配符）且本地/仓库均不存在，这三个命令会输出“未找到/无依赖/没有软件包依赖它”提示并返回 `0`。
    - `1`：未指定包名，或包含通配符 `* ? []` 时匹配数量为 0。

### 3.5 `apm download`

- 用法：`apm download [--dry-run|-s|--simulate] [--print-uris|--print-uri] [--directory=<dir>] [--] <pkg|glob>...`
- 说明：目录选项必须使用 `--directory=<dir>` 等号格式。
- Return Code：
    - `0`：全部包下载成功（或 `--dry-run` / `--print-uris` 正常输出）。
    - `1`：未指定包名、未知选项、包不在仓库、通配符无匹配、索引准备失败、或下载/校验失败。
    - `130`：下载过程中被 `SIGINT` 中断。

### 3.6 `apm debug`

- 用法：`apm debug`
- Return Code：`0`（只读打印主机、APM 状态、仓库、base 环境与环境变量信息）。

---

## 4. 容器运行与启动命令（用户态，无需 root，不拿写锁）

| **命令** | **用法** | **前置检查失败（Return Code）** | **正常启动后（Return Code）** |
| --- | --- | --- | --- |
| `apm run` | `apm run <pkg> [EXEC_PATH] [args...]` | `1`：未传 `<pkg>`、包目录 `$APM_STATE_DIR/<pkg>` 不存在、缺少 base 或 `ace-run`、overlayfs 挂载失败（注：不传 `EXEC_PATH` 时转调 `launch`）。 | 原样透传容器内命令（`ace-run`）的退出码（`0~255`）；收到 `SIGINT` 返回 `130`，`SIGTERM`/`SIGHUP` 返回 `143`。 |
| `apm launch` | `apm launch <pkg> [args...]` | `1`：未传 `<pkg>`、包目录不存在、找不到非 `NoDisplay=true` 的 `.desktop` 文件或 `Exec=` 为空。 | 原样透传 `amber-pm-app-launcher` 及其拉起命令的退出码（`0~255`）。 |
| `apm sandbox-run` | `apm sandbox-run <pkg> [EXEC_PATH] [args...]` | 同 `apm run`（仅预设 `APM_USE_SANDBOX=1` 后转发到 `run`）。 | 同 `apm run`。 |
| `apm bwrap-run` | `apm bwrap-run <pkg> [EXEC_PATH] [args...]` | 同 `apm run`（仅预设 `APM_USE_BWRAP=1` 后转发到 `run`）。 | 同 `apm run`。 |

---

## 5. 帮助、版本、已移除命令与彩蛋

| **命令** | **Return Code** | **说明** |
| --- | --- | --- |
| `apm`（无参数）、`-h`、`--help`、`--help-all` | `0` | 输出帮助到 `stdout` |
| `-v`、`--version` | `0` | 输出版本号到 `stdout` |
| `apm moo`、`apm amber`、`apm xmp360`、`apm bronya` | `0` | 彩蛋输出 |
| `apm changelog` | `1` | 2.0+ 已移除，直接输出错误提示并退出 |
| 未知子命令 | `1` | 输出简要帮助并退出 |

---

## 6. 桥接件开发注意事项

1. 流隔离规范：`list`/`search`/`show`/`policy`/`depends`/`rdepends`/`download --print-uris`/`debug`/`--version` 的结果输出到 `stdout`；日志（`[INFO]:`/`[WARN]:`/`[ERROR]:`/`[DEBUG]:`）、进度条和交互确认提示全部输出到 `stderr`。
2. 写命令调用模板：
    - 调 `install`、`remove`、`autoremove` 时固定加 `-y`，并关闭 `stdin`（`< /dev/null`），防止在确认阶段阻塞。
    - 调 `ssinstall`、`ssaudit`、`update`、`clean`、`hold`、`unhold` 时不要传 `-y`。
    - 固定环境变量：`APM_LANG=en`、`APM_NO_PROGRESS=1`，必要时配合 `APM_LOCK_TIMEOUT` 与 `APM_NO_AUTO_UPDATE=1`。
3. 错误细分限制：由于 `install`/`update`/`ssinstall` 等失败时统一返回 `1`，桥接件在收到非零退出码时需保留或解析 `stderr` 的 `[ERROR]:` 行以区分权限不足、锁超时、验签失败、哈希不匹配、越界路径或网络错误。
