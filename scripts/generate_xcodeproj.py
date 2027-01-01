#!/usr/bin/env python3
"""Generate a clean, deterministic Xcode project (Notefold.xcodeproj) referencing
the local Swift 6 packages, main iPadOS app target, and WidgetKit extension target.
"""

from __future__ import annotations

import hashlib
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
PBXPROJ = PROJECT_ROOT / "Notefold.xcodeproj" / "project.pbxproj"

APP_SWIFT_FILES = [
    "App/NotefoldApp.swift",
    "DesignSystem/NotefoldTheme.swift",
    "Features/Root/NotefoldAppState.swift",
    "Features/Root/NotefoldRootView.swift",
    "Features/Onboarding/OnboardingView.swift",
    "Features/Library/LibraryView.swift",
    "Features/Notebook/NotebookCanvasView.swift",
    "Features/Whiteboard/WhiteboardView.swift",
    "Features/PDFReader/PDFReaderView.swift",
    "Features/TypedDocs/TypedDocEditorView.swift",
    "Features/Search/SearchAndStudyViews.swift",
    "Features/Assistant/AssistantAndVaultViews.swift",
    "Features/Settings/SettingsAndHistoryViews.swift",
    "Extensions/AppIntents/NotefoldIntents.swift",
]

WIDGET_SWIFT_FILES = [
    "Extensions/NotefoldWidgets/NotefoldWidgetBundle.swift",
]

PACKAGE_PRODUCTS = [
    "NotefoldCore",
    "SecurityKit",
    "InkEngine",
    "DocumentStore",
    "PDFEngine",
    "TypedDocEngine",
    "StudyTools",
    "AIAgentCore",
    "SyncEngine",
]


def oid(label: str) -> str:
    return hashlib.sha1(f"notefold::{label}".encode("utf-8")).hexdigest()[:24].upper()


def generate() -> str:
    # Verify all referenced files exist
    for rel in APP_SWIFT_FILES + WIDGET_SWIFT_FILES:
        if not (PROJECT_ROOT / rel).exists():
            raise FileNotFoundError(f"Missing source file: {rel}")

    build_files: list[str] = []
    file_refs: list[str] = []
    app_sources_refs: list[str] = []
    widget_sources_refs: list[str] = []
    app_pkg_deps: list[str] = []
    app_pkg_build_files: list[str] = []
    pkg_products_section: list[str] = []

    def add_file(rel: str, file_type: str, target_list: list[str] | None, build_phase: str = "sources") -> str:
        fr_id = oid(f"fileref:{rel}")
        name = Path(rel).name
        file_refs.append(
            f'\t\t{fr_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type}; path = "{rel}"; sourceTree = "<group>"; }};'
        )
        if target_list is not None:
            bf_id = oid(f"buildfile:{rel}")
            build_files.append(
                f'\t\t{bf_id} /* {name} in {build_phase} */ = {{isa = PBXBuildFile; fileRef = {fr_id} /* {name} */; }};'
            )
            target_list.append(f"\t\t\t\t{bf_id} /* {name} in {build_phase} */,")
        return fr_id

    for rel in APP_SWIFT_FILES:
        add_file(rel, "sourcecode.swift", app_sources_refs)

    for rel in WIDGET_SWIFT_FILES:
        add_file(rel, "sourcecode.swift", widget_sources_refs)

    assets_bf_list: list[str] = []
    assets_fr = add_file("Resources/Assets.xcassets", "folder.assetcatalog", assets_bf_list, "Resources")
    privacy_fr = add_file("Resources/PrivacyInfo.xcprivacy", "text.plist.xml", assets_bf_list, "Resources")
    info_fr = add_file("Resources/Info.plist", "text.plist.xml", None)
    ent_fr = add_file("Resources/Notefold.entitlements", "text.plist.entitlements", None)
    widget_info_fr = add_file("Extensions/NotefoldWidgets/Info.plist", "text.plist.xml", None)
    widget_ent_fr = add_file("Extensions/NotefoldWidgets/NotefoldWidgets.entitlements", "text.plist.entitlements", None)
    sbom_fr = add_file("sbom.cdx.json", "text.json", None)

    app_product_fr = oid("product:Notefold.app")
    widget_product_fr = oid("product:NotefoldWidgets.appex")
    file_refs.append(
        f'\t\t{app_product_fr} /* Notefold.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Notefold.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f'\t\t{widget_product_fr} /* NotefoldWidgets.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = NotefoldWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )

    local_pkg_ref_id = oid("localpkg:NotefoldPackages")
    for prod in PACKAGE_PRODUCTS:
        pd_id = oid(f"pkgprod:{prod}")
        bf_id = oid(f"pkgbf:{prod}")
        pkg_products_section.append(
            f'\t\t{pd_id} /* {prod} */ = {{isa = XCSwiftPackageProductDependency; package = {local_pkg_ref_id} /* XCLocalSwiftPackageReference "." */; productName = {prod}; }};'
        )
        build_files.append(
            f'\t\t{bf_id} /* {prod} in Frameworks */ = {{isa = PBXBuildFile; productRef = {pd_id} /* {prod} */; }};'
        )
        app_pkg_deps.append(f"\t\t\t\t{pd_id} /* {prod} */,")
        app_pkg_build_files.append(f"\t\t\t\t{bf_id} /* {prod} in Frameworks */,")

    # Embed widget appex in app target
    embed_bf_id = oid("embed:NotefoldWidgets.appex")
    build_files.append(
        f'\t\t{embed_bf_id} /* NotefoldWidgets.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {widget_product_fr} /* NotefoldWidgets.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};'
    )

    all_source_fr_lines = []
    for rel in APP_SWIFT_FILES + WIDGET_SWIFT_FILES:
        all_source_fr_lines.append(f'\t\t\t\t{oid(f"fileref:{rel}")} /* {Path(rel).name} */,')

    # Target dependency (App depends on Widget extension)
    dep_proxy_id = oid("proxy:NotefoldWidgets")
    target_dep_id = oid("dep:NotefoldWidgets")

    project_id = oid("project")
    app_target_id = oid("target:Notefold")
    widget_target_id = oid("target:NotefoldWidgets")
    main_group_id = oid("group:main")
    products_group_id = oid("group:products")
    app_sources_phase = oid("phase:app:sources")
    app_frameworks_phase = oid("phase:app:frameworks")
    app_resources_phase = oid("phase:app:resources")
    app_embed_phase = oid("phase:app:embed")
    widget_sources_phase = oid("phase:widget:sources")
    widget_frameworks_phase = oid("phase:widget:frameworks")
    widget_resources_phase = oid("phase:widget:resources")
    proj_cfg_list = oid("cfglist:project")
    proj_debug = oid("cfg:project:debug")
    proj_release = oid("cfg:project:release")
    app_cfg_list = oid("cfglist:app")
    app_debug = oid("cfg:app:debug")
    app_release = oid("cfg:app:release")
    widget_cfg_list = oid("cfglist:widget")
    widget_debug = oid("cfg:widget:debug")
    widget_release = oid("cfg:widget:release")

    def proj_cfg(cid: str, name: str, is_debug: bool) -> str:
        opt = "NO" if is_debug else "YES"
        comp = "Onone" if is_debug else "O"
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = {"dwarf" if is_debug else "dwarf-with-dsym"};
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tENABLE_TESTABILITY = {opt};
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 18.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = {"INCLUDE_SOURCE" if is_debug else "NO"};
\t\t\t\tONLY_ACTIVE_ARCH = {"YES" if is_debug else "NO"};
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-{comp}";
\t\t\t\tSWIFT_STRICT_CONCURRENCY = complete;
\t\t\t\tSWIFT_VERSION = 6.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 2;
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    def app_cfg(cid: str, name: str) -> str:
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = brandRoyalAzure;
\t\t\t\tCODE_SIGN_ENTITLEMENTS = Resources/Notefold.entitlements;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = Resources/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 18.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.notefold.app;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSUPPORTS_MACCATALYST = NO;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_STRICT_CONCURRENCY = complete;
\t\t\t\tSWIFT_VERSION = 6.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 2;
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    def widget_cfg(cid: str, name: str) -> str:
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tAPPLICATION_EXTENSION_API_ONLY = YES;
\t\t\t\tCODE_SIGN_ENTITLEMENTS = Extensions/NotefoldWidgets/NotefoldWidgets.entitlements;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = Extensions/NotefoldWidgets/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 18.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@executable_path/../../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.notefold.app.widgets;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSWIFT_STRICT_CONCURRENCY = complete;
\t\t\t\tSWIFT_VERSION = 6.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 2;
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    return f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{dep_proxy_id} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_id} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {widget_target_id};
\t\t\tremoteInfo = NotefoldWidgets;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
\t\t{app_embed_phase} /* Embed Foundation Extensions */ = {{
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\t{embed_bf_id} /* NotefoldWidgets.appex in Embed Foundation Extensions */,
\t\t\t);
\t\t\tname = "Embed Foundation Extensions";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{app_frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(app_pkg_build_files)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{widget_frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{main_group_id} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(all_source_fr_lines)}
\t\t\t\t{assets_fr} /* Assets.xcassets */,
\t\t\t\t{privacy_fr} /* PrivacyInfo.xcprivacy */,
\t\t\t\t{info_fr} /* Info.plist */,
\t\t\t\t{ent_fr} /* Notefold.entitlements */,
\t\t\t\t{widget_info_fr} /* Info.plist */,
\t\t\t\t{widget_ent_fr} /* NotefoldWidgets.entitlements */,
\t\t\t\t{sbom_fr} /* sbom.cdx.json */,
\t\t\t\t{products_group_id} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{products_group_id} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{app_product_fr} /* Notefold.app */,
\t\t\t\t{widget_product_fr} /* NotefoldWidgets.appex */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{app_target_id} /* Notefold */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget "Notefold" */;
\t\t\tbuildPhases = (
\t\t\t\t{app_sources_phase} /* Sources */,
\t\t\t\t{app_frameworks_phase} /* Frameworks */,
\t\t\t\t{app_resources_phase} /* Resources */,
\t\t\t\t{app_embed_phase} /* Embed Foundation Extensions */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{target_dep_id} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = Notefold;
\t\t\tpackageProductDependencies = (
{chr(10).join(app_pkg_deps)}
\t\t\t);
\t\t\tproductName = Notefold;
\t\t\tproductReference = {app_product_fr} /* Notefold.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{widget_target_id} /* NotefoldWidgets */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {widget_cfg_list} /* Build configuration list for PBXNativeTarget "NotefoldWidgets" */;
\t\t\tbuildPhases = (
\t\t\t\t{widget_sources_phase} /* Sources */,
\t\t\t\t{widget_frameworks_phase} /* Frameworks */,
\t\t\t\t{widget_resources_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = NotefoldWidgets;
\t\t\tproductName = NotefoldWidgets;
\t\t\tproductReference = {widget_product_fr} /* NotefoldWidgets.appex */;
\t\t\tproductType = "com.apple.product-type.app-extension";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 2630;
\t\t\t\tLastUpgradeCheck = 2630;
\t\t\t}};
\t\t\tbuildConfigurationList = {proj_cfg_list} /* Build configuration list for PBXProject "Notefold" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {main_group_id};
\t\t\tpackageReferences = (
\t\t\t\t{local_pkg_ref_id} /* XCLocalSwiftPackageReference "." */,
\t\t\t);
\t\t\tproductRefGroup = {products_group_id} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{app_target_id} /* Notefold */,
\t\t\t\t{widget_target_id} /* NotefoldWidgets */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{app_resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(assets_bf_list)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{widget_resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{app_sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(app_sources_refs)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{widget_sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(widget_sources_refs)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{target_dep_id} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {widget_target_id} /* NotefoldWidgets */;
\t\t\ttargetProxy = {dep_proxy_id} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
{proj_cfg(proj_debug, "Debug", True)}
{proj_cfg(proj_release, "Release", False)}
{app_cfg(app_debug, "Debug")}
{app_cfg(app_release, "Release")}
{widget_cfg(widget_debug, "Debug")}
{widget_cfg(widget_release, "Release")}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{proj_cfg_list} /* Build configuration list for PBXProject "Notefold" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{proj_debug} /* Debug */,
\t\t\t\t{proj_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{app_cfg_list} /* Build configuration list for PBXNativeTarget "Notefold" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{app_debug} /* Debug */,
\t\t\t\t{app_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{widget_cfg_list} /* Build configuration list for PBXNativeTarget "NotefoldWidgets" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{widget_debug} /* Debug */,
\t\t\t\t{widget_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */

/* Begin XCLocalSwiftPackageReference section */
\t\t{local_pkg_ref_id} /* XCLocalSwiftPackageReference "." */ = {{
\t\t\tisa = XCLocalSwiftPackageReference;
\t\t\trelativePath = .;
\t\t}};
/* End XCLocalSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
{chr(10).join(pkg_products_section)}
/* End XCSwiftPackageProductDependency section */
\t}};
\trootObject = {project_id} /* Project object */;
}}
"""


def main() -> None:
    PBXPROJ.parent.mkdir(parents=True, exist_ok=True)
    PBXPROJ.write_text(generate(), encoding="utf-8")
    # Also emit shared scheme so Xcode & xcodebuild see `Notefold` immediately
    scheme_dir = PROJECT_ROOT / "Notefold.xcodeproj" / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    app_id = oid("target:Notefold")
    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2630" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_id}" BuildableName="Notefold.app" BlueprintName="Notefold" ReferencedContainer="container:Notefold.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_id}" BuildableName="Notefold.app" BlueprintName="Notefold" ReferencedContainer="container:Notefold.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
"""
    (scheme_dir / "Notefold.xcscheme").write_text(scheme, encoding="utf-8")
    print(f"Generated Xcode project -> {PBXPROJ}")


if __name__ == "__main__":
    main()
