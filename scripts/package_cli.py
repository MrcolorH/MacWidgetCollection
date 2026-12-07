#!/usr/bin/env python3
"""
MacWidgetCollection 动态自选打包器
- 动态扫描 apps/*/module.json
- 支持纯终端交互式多选，也支持 CLI 参数自动化构建
- 支持“整合多功能打包 (MacWidgetHub.app)”与“单独纯净打包”双模式
"""

import argparse
import glob
import json
import os
import plistlib
import shutil
import subprocess
import sys
import termios
import tty
from pathlib import Path
from typing import Any, Dict, List

ROOT_DIR = Path(__file__).resolve().parent.parent
APPS_DIR = ROOT_DIR / "apps"
HOST_DIR = ROOT_DIR / "host" / "MacWidgetHub"
DIST_DIR = ROOT_DIR / "dist"
DEFAULT_SIGN_IDENTITY = os.environ.get("SIGN_IDENTITY", "MacBatteryTray Local Signing")
HOST_BUNDLE_ID = "com.local.MacWidgetHub"


def discover_modules() -> List[Dict[str, Any]]:
    modules: List[Dict[str, Any]] = []
    for manifest_path in sorted(glob.glob(str(APPS_DIR / "*" / "module.json"))):
        with open(manifest_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        data["_manifestPath"] = manifest_path
        data["_appDir"] = str(Path(manifest_path).parent)
        modules.append(data)
    return modules


def get_sign_identity() -> str:
    res = subprocess.run(
        ["security", "find-identity", "-v", "-p", "codesigning"],
        capture_output=True,
        text=True,
    )
    if DEFAULT_SIGN_IDENTITY in res.stdout:
        return DEFAULT_SIGN_IDENTITY
    print(f"⚠️ 未找到签名证书 '{DEFAULT_SIGN_IDENTITY}'，将回退至临时签名 '-'")
    return "-"


def read_key() -> str:
    fd = sys.stdin.fileno()
    old_settings = termios.tcgetattr(fd)
    try:
        tty.setraw(fd)
        ch = sys.stdin.read(1)
        if ch == "\x1b":
            seq = sys.stdin.read(2)
            return ch + seq
        return ch
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)


def interactive_select_mode() -> str:
    options = [
        ("hub", "整合多功能打包 (生成单窗口多 Tab 的 MacWidgetHub.app)"),
        ("single", "单独纯净打包   (分别调用选中 App 的原生独立脚本)"),
    ]
    idx = 0
    while True:
        sys.stdout.write("\033[2J\033[H")
        print("==================================================")
        print("📦 MacWidgetCollection 终端自选打包工具")
        print("==================================================")
        print("请选择打包模式 (↑/↓ 切换, Enter 确认, q 退出):\n")
        for i, (_, label) in enumerate(options):
            cursor = "❯" if i == idx else " "
            print(f"  {cursor} {i + 1}. {label}")
        sys.stdout.flush()

        key = read_key()
        if key in ("\x1b[A", "k"):
            idx = (idx - 1) % len(options)
        elif key in ("\x1b[B", "j"):
            idx = (idx + 1) % len(options)
        elif key == "1":
            return "hub"
        elif key == "2":
            return "single"
        elif key in ("\r", "\n"):
            return options[idx][0]
        elif key in ("q", "\x03"):
            sys.exit(0)


def interactive_select_modules(modules: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    selected = [True] * len(modules)
    idx = 0
    while True:
        sys.stdout.write("\033[2J\033[H")
        print("==================================================")
        print("🧩 动态扫描到以下可用模块 (共 {} 个)".format(len(modules)))
        print("==================================================")
        print("请勾选要打包的模块 (↑/↓ 移动, Space 勾选, a 全选/取消, Enter 确认, q 退出):\n")
        for i, mod in enumerate(modules):
            cursor = "❯" if i == idx else " "
            mark = "x" if selected[i] else " "
            print(f"  {cursor} [{mark}] {i + 1}. {mod['displayName']}")
            print(f"         {mod['description']}")
        print("")
        count = sum(1 for s in selected if s)
        print(f"当前已选: {count} 个模块")
        sys.stdout.flush()

        key = read_key()
        if key in ("\x1b[A", "k"):
            idx = (idx - 1) % len(modules)
        elif key in ("\x1b[B", "j"):
            idx = (idx + 1) % len(modules)
        elif key == " ":
            selected[idx] = not selected[idx]
        elif key == "a":
            target = not all(selected)
            selected = [target] * len(modules)
        elif key.isdigit() and 1 <= int(key) <= len(modules):
            pos = int(key) - 1
            selected[pos] = not selected[pos]
            idx = pos
        elif key in ("\r", "\n"):
            chosen = [m for m, s in zip(modules, selected) if s]
            if not chosen:
                continue
            return chosen
        elif key in ("q", "\x03"):
            sys.exit(0)


def interactive_confirm_install() -> bool:
    ans = input("\n是否同时安装到 /Applications 并注册桌面小组件？[y/N]: ").strip().lower()
    return ans in ("y", "yes")


def run_cmd(cmd: List[str], cwd: Path = ROOT_DIR) -> None:
    print(f"▶ {' '.join(cmd)}")
    subprocess.run(cmd, cwd=str(cwd), check=True)


def build_single(modules: List[Dict[str, Any]], install: bool) -> None:
    DIST_DIR.mkdir(parents=True, exist_ok=True)
    for mod in modules:
        print(f"\n================ 单独纯净打包: {mod['id']} ================")
        script_path = ROOT_DIR / mod["standaloneBuildScript"]
        cmd = [str(script_path)]
        if install and mod["id"] == "FocusTime":
            cmd.append("--install")
        run_cmd(cmd)

        src_app = ROOT_DIR / mod["standaloneAppOutput"]
        dst_app = DIST_DIR / src_app.name
        if src_app.exists():
            if dst_app.exists():
                shutil.rmtree(dst_app)
            shutil.copytree(src_app, dst_app, symlinks=True)
            print(f"✅ 已导出独立应用至: {dst_app}")

        if install and mod["id"] != "FocusTime":
            install_script = Path(mod["_appDir"]) / "scripts" / "install.sh"
            if install_script.exists():
                run_cmd([str(install_script)])


def generate_host_package_and_registry(selected: List[Dict[str, Any]]) -> None:
    package_deps = ['        .package(path: "../WidgetHubKit")']
    target_deps = ['                .product(name: "WidgetHubKit", package: "WidgetHubKit")']
    imports = ["import WidgetHubKit"]
    entries = []

    for mod in selected:
        rel_pkg = os.path.relpath(ROOT_DIR / mod["packagePath"], HOST_DIR)
        pkg_name = Path(mod["packagePath"]).name
        module_name = mod["moduleName"]
        entry_class = mod["entryClass"]

        package_deps.append(f'        .package(path: "{rel_pkg}")')
        target_deps.append(f'                .product(name: "{module_name}", package: "{pkg_name}")')
        imports.append(f"import {module_name}")
        entries.append(f"        {entry_class}.self")

    package_swift = f"""// swift-tools-version: 5.9
// 由 package.sh 根据勾选模块动态生成，请勿手动提交覆盖
import PackageDescription

let package = Package(
    name: "MacWidgetHub",
    platforms: [
        .macOS("15.0")
    ],
    products: [
        .executable(
            name: "MacWidgetHub",
            targets: ["MacWidgetHub"]
        )
    ],
    dependencies: [
{",\n".join(package_deps)}
    ],
    targets: [
        .executableTarget(
            name: "MacWidgetHub",
            dependencies: [
{",\n".join(target_deps)}
            ],
            path: "Sources/MacWidgetHub",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WidgetKit"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
"""
    (HOST_DIR / "Package.swift").write_text(package_swift, encoding="utf-8")

    registry_swift = f"""{chr(10).join(imports)}

/// 由打包脚本 (package.sh) 根据用户勾选的模块自动生成，请勿手动修改
enum GeneratedModuleRegistry {{
    static let modules: [any WidgetAppModule.Type] = [
{",\n".join(entries)}
    ]
}}
"""
    (HOST_DIR / "Sources" / "MacWidgetHub" / "GeneratedModuleRegistry.swift").write_text(
        registry_swift, encoding="utf-8"
    )


def write_merged_info_plist(selected: List[Dict[str, Any]], output_plist: Path) -> None:
    url_schemes: List[str] = []
    usage_descriptions: Dict[str, str] = {}

    for mod in selected:
        info = mod.get("infoPlist", {})
        for s in info.get("urlSchemes", []):
            if s not in url_schemes:
                url_schemes.append(s)
        for k, v in info.get("usageDescriptions", {}).items():
            usage_descriptions[k] = v

    plist_data: Dict[str, Any] = {
        "CFBundleDevelopmentRegion": "zh_CN",
        "CFBundleDisplayName": "MacWidgetHub",
        "CFBundleExecutable": "MacWidgetHub",
        "CFBundleIdentifier": HOST_BUNDLE_ID,
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleName": "MacWidgetHub",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0.0",
        "CFBundleVersion": "1",
        "LSMinimumSystemVersion": "15.0",
        "LSUIElement": False,
        "NSPrincipalClass": "NSApplication",
    }

    if (output_plist.parent / "Resources" / "AppIcon.icns").exists():
        plist_data["CFBundleIconFile"] = "AppIcon"

    if url_schemes:
        plist_data["CFBundleURLTypes"] = [
            {
                "CFBundleURLName": HOST_BUNDLE_ID,
                "CFBundleURLSchemes": url_schemes,
            }
        ]

    for k, v in usage_descriptions.items():
        plist_data[k] = v

    with open(output_plist, "wb") as f:
        plistlib.dump(plist_data, f)


def write_merged_entitlements(selected: List[Dict[str, Any]], output_ent: Path) -> None:
    app_groups: List[str] = []
    for mod in selected:
        for grp in mod.get("entitlements", {}).get("applicationGroups", []):
            if grp not in app_groups:
                app_groups.append(grp)

    ent_data: Dict[str, Any] = {
        "com.apple.security.app-sandbox": False,
    }
    if app_groups:
        ent_data["com.apple.security.application-groups"] = app_groups

    with open(output_ent, "wb") as f:
        plistlib.dump(ent_data, f)


def build_hub_binary(selected: List[Dict[str, Any]], output_bin: Path) -> None:
    build_tmp = DIST_DIR / ".hub_build_tmp"
    if build_tmp.exists():
        shutil.rmtree(build_tmp)
    build_tmp.mkdir(parents=True, exist_ok=True)

    target_triple = "arm64-apple-macos15.0"
    object_files: List[str] = []
    all_frameworks = {"AppKit", "SwiftUI", "WidgetKit", "ServiceManagement"}

    # 1. 编译 WidgetHubKit
    kit_obj = build_tmp / "WidgetHubKit.o"
    run_cmd([
        "xcrun", "-sdk", "macosx", "swiftc",
        "-O", "-parse-as-library", "-target", target_triple,
        "-module-name", "WidgetHubKit",
        "-emit-module", "-emit-module-path", str(build_tmp / "WidgetHubKit.swiftmodule"),
        "-emit-object", "-o", str(kit_obj),
        str(ROOT_DIR / "host" / "WidgetHubKit" / "Sources" / "WidgetHubKit" / "WidgetAppModule.swift"),
    ])
    object_files.append(str(kit_obj))

    # 2. 逐个编译选中的独立模块（保持命名空间隔离）
    for mod in selected:
        mod_name = mod["moduleName"]
        mod_obj = build_tmp / f"{mod_name}.o"
        sources = [str(ROOT_DIR / s) for s in mod["sources"]]
        for fw in mod.get("frameworks", []):
            all_frameworks.add(fw)

        cmd = [
            "xcrun", "-sdk", "macosx", "swiftc",
            "-O", "-wmo", "-parse-as-library", "-target", target_triple,
            "-module-name", mod_name,
            "-I", str(build_tmp),
            "-emit-module", "-emit-module-path", str(build_tmp / f"{mod_name}.swiftmodule"),
            "-emit-object", "-o", str(mod_obj),
        ] + sources
        run_cmd(cmd)
        object_files.append(str(mod_obj))

    # 3. 编译并链接 MacWidgetHub 主程序
    host_sources = [
        str(HOST_DIR / "Sources" / "MacWidgetHub" / "GeneratedModuleRegistry.swift"),
        str(HOST_DIR / "Sources" / "MacWidgetHub" / "MacWidgetHubApp.swift"),
    ]
    fw_flags: List[str] = []
    for fw in sorted(all_frameworks):
        fw_flags.extend(["-framework", fw])

    link_cmd = [
        "xcrun", "-sdk", "macosx", "swiftc",
        "-O", "-parse-as-library", "-target", target_triple,
        "-I", str(build_tmp),
        "-o", str(output_bin),
    ] + fw_flags + host_sources + object_files
    run_cmd(link_cmd)
    shutil.rmtree(build_tmp, ignore_errors=True)


def build_hub(selected: List[Dict[str, Any]], install: bool) -> None:
    print("\n==================================================")
    print("🚀 开始整合打包 MacWidgetHub.app")
    print("已选模块:", ", ".join(m["id"] for m in selected))
    print("==================================================")

    DIST_DIR.mkdir(parents=True, exist_ok=True)
    app_bundle = DIST_DIR / "MacWidgetHub.app"
    contents_dir = app_bundle / "Contents"
    macos_dir = contents_dir / "MacOS"
    resources_dir = contents_dir / "Resources"
    plugins_dir = contents_dir / "PlugIns"

    if app_bundle.exists():
        shutil.rmtree(app_bundle)
    macos_dir.mkdir(parents=True, exist_ok=True)
    resources_dir.mkdir(parents=True, exist_ok=True)
    plugins_dir.mkdir(parents=True, exist_ok=True)

    # 1. 动态生成 GeneratedModuleRegistry.swift
    print("📝 [1/5] 生成动态模块注册表...")
    generate_host_package_and_registry(selected)

    # 2. 编译 MacWidgetHub 主程序（模块化 swiftc 编译，无第三方工具依赖）
    print("⚡ [2/5] 编译 MacWidgetHub 主程序...")
    build_hub_binary(selected, macos_dir / "MacWidgetHub")

    # 生成 MacWidgetHub 专属应用图标
    icon_script = HOST_DIR / "Resources" / "make_hub_icon.swift"
    if icon_script.exists():
        iconset_dir = DIST_DIR / ".HubIcon.iconset"
        shutil.rmtree(iconset_dir, ignore_errors=True)
        run_cmd(["swift", str(icon_script), str(iconset_dir)])
        run_cmd(["iconutil", "-c", "icns", str(iconset_dir), "-o", str(resources_dir / "AppIcon.icns")])
        shutil.rmtree(iconset_dir, ignore_errors=True)

    # 3. 合并 Info.plist 与 Entitlements
    print("🧩 [3/5] 合并权限声明与 URL Schemes...")
    write_merged_info_plist(selected, contents_dir / "Info.plist")
    merged_ent = DIST_DIR / ".MacWidgetHub.entitlements"
    write_merged_entitlements(selected, merged_ent)

    # 4. 嵌入并重签名所选模块的 Widget Extension (.appex)
    print("🔌 [4/5] 嵌入所选模块的桌面小组件 (.appex)...")
    sign_identity = get_sign_identity()
    embedded_widget_ids: List[str] = []

    for mod in selected:
        widget = mod.get("widgetExtension")
        if not widget:
            continue
        bundle_name = widget["bundleName"]
        standalone_app = ROOT_DIR / mod["standaloneAppOutput"]
        src_appex = standalone_app / "Contents" / "PlugIns" / bundle_name

        if not src_appex.exists():
            print(f"  ↳ 未检测到 {mod['id']} 的小组件缓存产物，先执行独立构建以提取 .appex...")
            run_cmd([str(ROOT_DIR / mod["standaloneBuildScript"])])

        if not src_appex.exists():
            raise FileNotFoundError(f"无法找到小组件产物: {src_appex}")

        dst_appex = plugins_dir / bundle_name
        shutil.copytree(src_appex, dst_appex, symlinks=True)

        # 改写 .appex 的 CFBundleIdentifier 为宿主前缀
        new_widget_id = f"{HOST_BUNDLE_ID}.{widget['bundleIdSuffix']}"
        ext_plist_path = dst_appex / "Contents" / "Info.plist"
        with open(ext_plist_path, "rb") as f:
            ext_plist = plistlib.load(f)
        ext_plist["CFBundleIdentifier"] = new_widget_id
        with open(ext_plist_path, "wb") as f:
            plistlib.dump(ext_plist, f)

        ent_path = ROOT_DIR / widget["entitlements"]
        run_cmd([
            "codesign", "--force", "--sign", sign_identity,
            "--entitlements", str(ent_path),
            str(dst_appex)
        ])
        embedded_widget_ids.append(new_widget_id)
        print(f"  ✓ 已嵌入 {bundle_name} ({new_widget_id})")

    # 5. 对主 App Bundle 进行签名
    print(f"🔏 [5/5] 对 MacWidgetHub.app 进行签名 ({sign_identity})...")
    run_cmd([
        "codesign", "--force", "--sign", sign_identity,
        "--entitlements", str(merged_ent),
        str(app_bundle)
    ])
    merged_ent.unlink(missing_ok=True)

    print(f"\n✅ 整合打包成功！产物路径: {app_bundle}")

    if install:
        target_app = Path("/Applications/MacWidgetHub.app")
        print(f"\n📲 正在安装到 {target_app}...")
        # 1. 覆盖前先结束旧版宿主与插件进程，并注销旧路径下的插件缓存
        subprocess.run(["killall", "MacWidgetHub"], stderr=subprocess.DEVNULL)
        for mod in selected:
            widget = mod.get("widgetExtension")
            if widget:
                exec_name = Path(widget["bundleName"]).stem
                subprocess.run(["killall", exec_name], stderr=subprocess.DEVNULL)

        if (target_app / "Contents" / "PlugIns").exists():
            for old_appex in (target_app / "Contents" / "PlugIns").glob("*.appex"):
                subprocess.run(["pluginkit", "-r", str(old_appex)], stderr=subprocess.DEVNULL)

        # 2. 覆盖安装并刷新时间戳
        if target_app.exists():
            shutil.rmtree(target_app)
        shutil.copytree(app_bundle, target_app, symlinks=True)
        run_cmd(["touch", str(target_app)])
        run_cmd([
            "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
            "-f", str(target_app)
        ])

        # 3. 逐个注册并启用插件，同时校验是否注册成功
        for mod in selected:
            widget = mod.get("widgetExtension")
            if not widget:
                continue
            appex_installed = target_app / "Contents" / "PlugIns" / widget["bundleName"]
            wid = f"{HOST_BUNDLE_ID}.{widget['bundleIdSuffix']}"
            run_cmd(["touch", str(appex_installed)])
            run_cmd(["pluginkit", "-a", str(appex_installed)])
            run_cmd(["pluginkit", "-e", "use", "-i", wid])

        # 4. 校验 pluginkit 列表，如有遗漏自动补注册
        check_res = subprocess.run(["pluginkit", "-m"], capture_output=True, text=True)
        for mod in selected:
            widget = mod.get("widgetExtension")
            if not widget:
                continue
            wid = f"{HOST_BUNDLE_ID}.{widget['bundleIdSuffix']}"
            if wid not in check_res.stdout:
                appex_installed = target_app / "Contents" / "PlugIns" / widget["bundleName"]
                print(f"  ↳ 检测到 {wid} 尚未出现在 pluginkit，自动重试注册...")
                run_cmd(["pluginkit", "-a", str(appex_installed)])
                run_cmd(["pluginkit", "-e", "use", "-i", wid])

        subprocess.run(["killall", "chronod", "NotificationCenter"], stderr=subprocess.DEVNULL)
        print("🎉 安装完成并已刷新系统小组件列表！")


def main() -> None:
    parser = argparse.ArgumentParser(description="MacWidgetCollection 动态自选打包工具")
    parser.add_argument("--list", action="store_true", help="列出所有动态扫描到的可用模块")
    parser.add_argument("--mode", choices=["hub", "single"], help="打包模式: hub(整合多功能) 或 single(单独纯净)")
    parser.add_argument("--apps", help="逗号分隔的模块 ID（如 FocusTime,MacBatteryTray）")
    parser.add_argument("--all", action="store_true", help="选中全部可用模块")
    parser.add_argument("--install", action="store_true", help="构建完成后安装到 /Applications 并注册小组件")
    args = parser.parse_args()

    modules = discover_modules()
    if not modules:
        print("❌ 未在 apps/*/module.json 中发现任何可用模块。")
        sys.exit(1)

    if args.list:
        print("可用模块清单:")
        for m in modules:
            print(f"  - {m['id']}: {m['displayName']} ({m['description']})")
        return

    # 非交互式或交互式确定模式与模块
    if args.mode or args.apps or args.all:
        mode = args.mode or "hub"
        if args.all:
            chosen = modules
        elif args.apps:
            wanted = {x.strip() for x in args.apps.split(",") if x.strip()}
            chosen = [m for m in modules if m["id"] in wanted]
            missing = wanted - {m["id"] for m in chosen}
            if missing:
                print(f"❌ 未找到模块: {', '.join(sorted(missing))}")
                sys.exit(1)
        else:
            print("❌ 非交互模式下请指定 --apps 或 --all")
            sys.exit(1)
        install = args.install
    else:
        mode = interactive_select_mode()
        chosen = interactive_select_modules(modules)
        install = args.install or interactive_confirm_install()

    if mode == "single":
        build_single(chosen, install)
    else:
        build_hub(chosen, install)


if __name__ == "__main__":
    main()
