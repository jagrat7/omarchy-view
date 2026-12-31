import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../common"
import "../../common" as Common
import "../../common/functions"
import "../../common/widgets"
import "../../services"
import "."

Item {
    id: root
    required property var panelWindow
    property var shell: panelWindow?.shell ?? null
    readonly property var appLibrary: shell?.appLibrary ?? null
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(panelWindow.screen)
    readonly property var toplevels: ToplevelManager.toplevels
    readonly property int effectiveActiveWorkspaceId: Math.max(1, Math.min(100, monitor?.activeWorkspace?.id ?? 1))
    readonly property int workspacesShown: Config.options.overview.rows * Config.options.overview.columns
    readonly property bool useWorkspaceMap: Config.options.overview.useWorkspaceMap
    readonly property var workspaceMap: Config.options.overview.workspaceMap
    readonly property int workspaceOffset: useWorkspaceMap ? Number(workspaceMap[root.monitor?.id] ?? 0) : 0
    readonly property int workspaceGroup: Math.floor((effectiveActiveWorkspaceId - workspaceOffset - 1) / workspacesShown)
    property bool monitorIsFocused: (Hyprland.focusedMonitor?.name == monitor.name)
    property var windows: HyprlandData.windowList
    property var windowByAddress: HyprlandData.windowByAddress
    property var windowAddresses: HyprlandData.addresses
    property string selectedWindowAddress: ""
    property int selectedWorkspaceId: 0
    property string workspaceKeys: ""
    property var windowsByWorkspace: ({})
    readonly property int highlightedWorkspace: selectedWorkspaceId > 0 ? selectedWorkspaceId : effectiveActiveWorkspaceId

    function workspaceKey(id) {
        return workspaceKeys.charAt(id - workspaceOffset - workspaceGroup * workspacesShown - 1)
    }

    // Prefer tiles sharing the current row or column before moving across the grid.
    function neighborWindow(dx, dy) {
        const wins = windowsByWorkspace[selectedWorkspaceId] ?? []
        const current = wins.find(w => w.address === selectedWindowAddress)
        if (!current)
            return null
        const axis = dx ? 0 : 1
        const cross = 1 - axis
        function center(w, i) { return w.at[i] + w.size[i] / 2 }
        let best = null
        let distance = Infinity
        for (const win of wins) {
            const along = (center(win, axis) - center(current, axis)) * (dx || dy)
            if (along <= 0 || win.at[cross] >= current.at[cross] + current.size[cross]
                    || current.at[cross] >= win.at[cross] + win.size[cross])
                continue
            const score = along + Math.abs(center(win, cross) - center(current, cross)) / 2
            if (score < distance) {
                best = win
                distance = score
            }
        }
        return best
    }

    component KeyBadge: Rectangle {
        required property string keyText
        required property bool highlighted
        visible: keyText.length > 0
        implicitWidth: Math.max(21, badgeText.implicitWidth + 10)
        implicitHeight: 21
        radius: 4
        color: highlighted ? Common.Color.accent : Common.Color.background
        border.color: Common.Color.accent
        Text {
            id: badgeText
            anchors.centerIn: parent
            text: parent.keyText
            font.family: Style.font.family
            font.pixelSize: 12
            font.bold: true
            color: parent.highlighted ? Common.Color.background : Common.Color.foreground
        }
    }
    property var workspaceIds: HyprlandData.workspaceIds
    property var monitorData: HyprlandData.monitors.find(m => m.id === root.monitor?.id)
    property real overviewScale: Config.options.overview.scale
    property color activeBorderColor: ColorUtils.applyAlpha(Common.Color.launcher.selectedText, 0.55)
    property color workspaceCursorFill: Common.Color.launcher.selectedBackground
    property color workspaceHoverFill: ColorUtils.applyAlpha(Common.Color.launcher.selectedText, 0.045)

    property real workspaceImplicitWidth: Math.round((monitorData?.transform % 2 === 1) ?
        ((monitor.height / monitor.scale - (monitorData?.reserved?.[0] ?? 0) - (monitorData?.reserved?.[2] ?? 0)) * root.overviewScale) :
        ((monitor.width / monitor.scale - (monitorData?.reserved?.[0] ?? 0) - (monitorData?.reserved?.[2] ?? 0)) * root.overviewScale))
    property real workspaceImplicitHeight: Math.round((monitorData?.transform % 2 === 1) ?
        ((monitor.width / monitor.scale - (monitorData?.reserved?.[1] ?? 0) - (monitorData?.reserved?.[3] ?? 0)) * root.overviewScale) :
        ((monitor.height / monitor.scale - (monitorData?.reserved?.[1] ?? 0) - (monitorData?.reserved?.[3] ?? 0)) * root.overviewScale))

    property real workspaceNumberMargin: 80
    property real workspaceNumberSize: Config.options.overview.workspaceNumberBaseSize * monitor.scale
    property int workspaceBorderThickness: Math.max(2, Style.normalBorderWidth + 1)
    property int workspaceLabelSize: Math.max(10, Math.round(root.workspaceImplicitHeight * 0.09))
    property int workspaceZ: 0
    property int windowZ: 1
    property int windowDraggingZ: 99999
    property real workspaceSpacing: Config.options.overview.workspaceSpacing
    property real scaledWorkspaceSpacing: Style.spaceReal(workspaceSpacing)
    readonly property real scrollingWorkspaceMaxWidth: root.workspaceImplicitWidth * Config.options.overview.scrollingWorkspaceMaxWidthMultiplier
    property string emptyWorkspaceWallpaperPath: Config.options.overview.emptyWorkspaceWallpaper
    property string specialEmptyWorkspaceWallpaperPath: Config.options.overview.specialEmptyWorkspaceWallpaper
    property bool showSpecialWorkspaces: Config.options.overview.showSpecialWorkspaces
    property var configuredSpecialWorkspaces: Config.options.overview.specialWorkspaces ?? []
    property int specialWorkspaceColumns: Math.max(1, Config.options.overview.specialWorkspaceColumns)
    property real emptyWorkspaceWallpaperOverlayOpacity: Math.max(0, Math.min(1, Config.options.overview.effects.emptyWorkspaceWallpaperOverlayOpacity))

    property int draggingFromWorkspace: -1
    property int draggingTargetWorkspace: -1
    property string draggingTargetSpecialWorkspace: ""
    property var dropTargetWindow: null
    property string dropZone: ""

    function clearDropHint() {
        dropTargetWindow = null
        dropZone = ""
    }
    property int previewRecaptureToken: 0
    property var allWorkspaces: HyprlandData.allWorkspaces
    property bool previewsEnabled: Config.options.overview.previewsEnabled
    property string previewModeRaw: Config.options.overview.previewMode
    property string previewMode: {
        const mode = `${previewModeRaw ?? "live"}`.trim().toLowerCase();
        return (mode === "event" || mode === "snapshot") ? "event" : "live";
    }
    property bool useEventPreviewRefresh: previewsEnabled && previewMode === "event"

    readonly property var monitorSpecialWorkspaceNames: {
        const names = [];
        for (const ws of (allWorkspaces ?? [])) {
            const name = `${ws?.name ?? ""}`;
            if (!name.startsWith("special:"))
                continue;
            if (`${ws?.monitor ?? ""}` !== `${root.monitor?.name ?? ""}`)
                continue;
            names.push(name.slice(8));
        }
        return names;
    }

    readonly property var specialWorkspaceNamesFromWindows: {
        const names = [];
        for (const addr in windowByAddress) {
            const win = windowByAddress[addr];
            if ((win?.monitor ?? -1) !== (root.monitor?.id ?? -1))
                continue;
            const wsName = `${win?.workspace?.name ?? ""}`;
            if (!wsName.startsWith("special:"))
                continue;
            names.push(wsName.slice(8));
        }
        return names;
    }

    readonly property var visibleSpecialWorkspaces: {
        if (!showSpecialWorkspaces)
            return [];

        const out = [];
        const pushUnique = (value) => {
            const cleaned = `${value ?? ""}`.trim();
            if (cleaned.length === 0 || out.includes(cleaned))
                return;
            out.push(cleaned);
        };

        for (const configured of configuredSpecialWorkspaces ?? [])
            pushUnique(configured);
        for (const name of monitorSpecialWorkspaceNames)
            pushUnique(name);
        for (const name of specialWorkspaceNamesFromWindows)
            pushUnique(name);

        return out;
    }

    readonly property bool hasSpecialWorkspaceSection: visibleSpecialWorkspaces.length > 0
    readonly property bool hasEmptyWorkspaceWallpaper: `${emptyWorkspaceWallpaperPath ?? ""}`.trim().length > 0
    readonly property bool hasSpecialEmptyWorkspaceWallpaper: `${specialEmptyWorkspaceWallpaperPath ?? ""}`.trim().length > 0
    readonly property string createSpecialWorkspaceTarget: "__create_special_workspace__"
    readonly property real specialWorkspaceTileHeight: root.workspaceImplicitHeight
    readonly property real specialStripGap: scaledWorkspaceSpacing * 1.8
    readonly property real specialStripPadding: Style.spacing.popupPadding
    readonly property real specialStripTitleHeight: Style.font.subtitle
    readonly property real specialStripTitleGap: Style.spacing.md
    readonly property real specialTileLabelHeight: Math.max(Style.spacing.controlHeight, Style.font.bodySmall + Style.spacing.controlPaddingY * 2)
    readonly property real specialTileLabelPadding: Style.spacing.controlPaddingX
    readonly property color specialPanelFill: Common.Color.launcher.background
    readonly property color specialTileFill: "transparent"
    readonly property color specialTileHoverFill: Common.Color.launcher.selectedBackground
    readonly property color specialDropFill: Common.Color.launcher.selectedBackground
    readonly property int totalSpecialTiles: visibleSpecialWorkspaces.length + 1
    readonly property real specialSectionWidth: workspaceColumnLayout.implicitWidth
    readonly property real specialGridInnerWidth: Math.max(0, root.specialSectionWidth - root.specialStripPadding * 2)
    readonly property int effectiveSpecialColumns: Math.max(1, Math.min(root.specialWorkspaceColumns, root.totalSpecialTiles))
    readonly property int specialWorkspaceRows: Math.ceil(root.totalSpecialTiles / root.effectiveSpecialColumns)
    readonly property real specialWorkspaceAspectCap: {
        let maxAspect = Math.max(1, root.workspaceImplicitWidth / Math.max(1, root.workspaceImplicitHeight));
        for (const name of visibleSpecialWorkspaces) {
            const geometry = root.specialWorkspaceGeometry(name, root.monitor?.id);
            const width = geometry?.width;
            const height = geometry?.height;
            if (!Number.isFinite(width) || !Number.isFinite(height) || height <= 0)
                continue;
            maxAspect = Math.max(maxAspect, width / height);
        }
        return maxAspect;
    }
    readonly property real specialWorkspaceTileWidth: {
        const gaps = Math.max(0, root.effectiveSpecialColumns - 1);
        const rawWidth = (root.specialGridInnerWidth - gaps * root.scaledWorkspaceSpacing) / root.effectiveSpecialColumns;
        const aspectWidth = root.specialWorkspaceTileHeight * root.specialWorkspaceAspectCap;
        const cappedWidth = Math.min(rawWidth, aspectWidth);
        return Math.max(80 * root.overviewScale, cappedWidth);
    }
    readonly property real specialGridUsedWidth: root.effectiveSpecialColumns * root.specialWorkspaceTileWidth + Math.max(0, root.effectiveSpecialColumns - 1) * root.scaledWorkspaceSpacing
    readonly property real specialGridOffsetX: root.specialStripPadding + Math.max(0, (root.specialGridInnerWidth - root.specialGridUsedWidth) / 2)
    readonly property real specialStripTop: workspaceColumnLayout.implicitHeight + root.scaledWorkspaceSpacing + root.specialStripGap
    readonly property real specialStripTilesTop: root.specialStripTop + root.specialStripPadding + root.specialStripTitleHeight + root.specialStripTitleGap
    readonly property real specialGridHeight: root.specialWorkspaceRows * root.specialWorkspaceTileHeight + Math.max(0, root.specialWorkspaceRows - 1) * root.scaledWorkspaceSpacing
    readonly property real specialStripHeight: root.specialStripPadding * 2 + root.specialStripTitleHeight + root.specialStripTitleGap + root.specialGridHeight

    function getWorkspaceRow(workspaceId) {
        if (!Number.isFinite(workspaceId))
            return 0;
        const adjusted = workspaceId - workspaceOffset;
        const normalRow = Math.floor((adjusted - 1) / Config.options.overview.columns) % Config.options.overview.rows;
        return Config.options.overview.orderBottomUp ? (Config.options.overview.rows - normalRow - 1) : normalRow;
    }

    function compactWorkspaceRow(rowIndex) {
        if (!Config.options.overview.hideEmptyRows || !root.rowsWithContent)
            return rowIndex;

        let compactIndex = 0;
        for (let i = 0; i < rowIndex; i++) {
            if (root.rowsWithContent.has(i))
                compactIndex += 1;
        }
        return compactIndex;
    }

    function getWorkspaceColumn(workspaceId) {
        if (!Number.isFinite(workspaceId))
            return 0;
        const adjusted = workspaceId - workspaceOffset;
        const normalCol = (adjusted - 1) % Config.options.overview.columns;
        return Config.options.overview.orderRightLeft ? (Config.options.overview.columns - normalCol - 1) : normalCol;
    }

    function getWorkspaceInCell(rowIndex, colIndex) {
        const mappedRow = Config.options.overview.orderBottomUp ? (Config.options.overview.rows - rowIndex - 1) : rowIndex;
        const mappedCol = Config.options.overview.orderRightLeft ? (Config.options.overview.columns - colIndex - 1) : colIndex;
        return (workspaceGroup * workspacesShown) + (mappedRow * Config.options.overview.columns) + mappedCol + 1 + workspaceOffset;
    }

    function stepWorkspace(delta) {
        if (!Number.isFinite(delta) || delta === 0)
            return;

        const currentId = monitor?.activeWorkspace?.id ?? effectiveActiveWorkspaceId;
        const minWorkspaceId = workspaceOffset + 1;
        let maxWorkspaceId = minWorkspaceId + workspacesShown - 1;
        for (const workspaceId of (workspaceIds ?? [])) {
            if (Number.isFinite(workspaceId) && workspaceId >= minWorkspaceId) {
                maxWorkspaceId = Math.max(maxWorkspaceId, workspaceId);
            }
        }
        maxWorkspaceId = Math.max(maxWorkspaceId, currentId);

        let targetId = currentId + delta;
        if (targetId < minWorkspaceId) {
            targetId = maxWorkspaceId;
        } else if (targetId > maxWorkspaceId) {
            targetId = minWorkspaceId;
        }
        if (Hyprland.usingLua) {
            Hyprland.dispatch(`hl.dsp.focus({workspace = '${targetId}'})`);
        } else {
            Hyprland.dispatch(`workspace ${targetId}`);
        }
    }

    function isSpecialWorkspace(windowData) {
        const wsName = `${windowData?.workspace?.name ?? ""}`;
        return wsName.startsWith("special:");
    }

    function specialWorkspaceName(windowData) {
        const wsName = `${windowData?.workspace?.name ?? ""}`;
        return wsName.startsWith("special:") ? wsName.slice(8) : "";
    }

    function specialWorkspaceIndex(name) {
        return visibleSpecialWorkspaces.indexOf(`${name ?? ""}`);
    }

    function specialWorkspaceLabel(name) {
        const raw = `${name ?? ""}`.trim();
        if (raw.length === 0)
            return "Special";
        return raw.replace(/[-_]+/g, " ");
    }

    function nextSpecialWorkspaceName() {
        const taken = new Set();
        for (const name of visibleSpecialWorkspaces)
            taken.add(`${name ?? ""}`.trim().toLowerCase());

        const base = "stash";
        if (!taken.has(base))
            return base;

        let index = 2;
        while (taken.has(`${base}-${index}`))
            index += 1;

        return `${base}-${index}`;
    }

    function wallpaperSource(path) {
        const trimmed = `${path ?? ""}`.trim();
        if (trimmed.length === 0)
            return "";
        if (trimmed.startsWith("file:/") || trimmed.startsWith("qrc:/") || trimmed.startsWith("image://") || trimmed.startsWith("http://") || trimmed.startsWith("https://"))
            return trimmed;
        if (trimmed.startsWith("/"))
            return `file://${trimmed}`;
        return trimmed;
    }

    function workspaceHasWindows(workspaceId) {
        if (!Number.isFinite(workspaceId))
            return false;

        for (const addr in windowByAddress) {
            const win = windowByAddress[addr];
            if (root.isSpecialWorkspace(win))
                continue;
            if ((win?.workspace?.id ?? -1) === workspaceId)
                return true;
        }
        return false;
    }

    function widthRatioForMonitor(sourceMonitorData) {
        if (!root.monitorData || !sourceMonitorData)
            return 1;

        const widgetWidth = (root.monitorData.transform % 2 === 1) ? (root.monitorData.height ?? 1) : (root.monitorData.width ?? 1);
        const sourceWidth = (sourceMonitorData.transform % 2 === 1) ? (sourceMonitorData.height ?? 1) : (sourceMonitorData.width ?? 1);
        const sourceScale = sourceMonitorData.scale ?? 1;
        const widgetScale = root.monitorData.scale ?? 1;
        return (widgetWidth * sourceScale) / (sourceWidth * widgetScale);
    }

    readonly property var scrollingWorkspaceGeometryById: {
        const scrollingWorkspaceIds = new Set();
        const geometries = {};

        for (const addr in windowByAddress) {
            const win = windowByAddress[addr];
            if (root.isSpecialWorkspace(win) || win?.mapped === false || win?.hidden === true)
                continue;

            const sourceMonitorData = HyprlandData.monitors.find(candidate => candidate.id === win?.monitor);
            const atX = win?.at?.[0];
            const width = win?.size?.[0];
            const positionBaseX = (sourceMonitorData?.x ?? 0) + (sourceMonitorData?.reserved?.[0] ?? 0);
            const geometryScaleX = root.overviewScale * root.widthRatioForMonitor(sourceMonitorData);
            const mappedX = (atX - positionBaseX) * geometryScaleX;
            const mappedRight = mappedX + width * geometryScaleX;
            const usesScrollingHandler = `${win?.fullscreenHandler ?? ""}`.trim().toLowerCase() === "scrolling";
            const tiledOutsideViewport = !win?.floating
                && Number.isFinite(mappedX)
                && Number.isFinite(mappedRight)
                && (mappedX < 0 || mappedRight > root.workspaceImplicitWidth);
            if (usesScrollingHandler || tiledOutsideViewport)
                scrollingWorkspaceIds.add(win?.workspace?.id);
        }

        for (const addr in windowByAddress) {
            const win = windowByAddress[addr];
            const workspaceId = win?.workspace?.id;
            if (!scrollingWorkspaceIds.has(workspaceId) || win?.mapped === false || win?.hidden === true)
                continue;

            const sourceMonitorData = HyprlandData.monitors.find(candidate => candidate.id === win?.monitor);
            const atX = win?.at?.[0];
            const width = win?.size?.[0];
            if (!sourceMonitorData || !Number.isFinite(atX) || !Number.isFinite(width))
                continue;

            const positionBaseX = (sourceMonitorData.x ?? 0) + (sourceMonitorData.reserved?.[0] ?? 0);
            const geometryScaleX = root.overviewScale * root.widthRatioForMonitor(sourceMonitorData);
            const mappedX = (atX - positionBaseX) * geometryScaleX;
            const mappedRight = mappedX + width * geometryScaleX;
            const current = geometries[workspaceId] ?? {
                minX: 0,
                maxX: root.workspaceImplicitWidth
            };
            current.minX = Math.min(current.minX, mappedX);
            current.maxX = Math.max(current.maxX, mappedRight);
            geometries[workspaceId] = current;
        }

        for (const workspaceId in geometries)
            geometries[workspaceId].width = Math.max(1, geometries[workspaceId].maxX - geometries[workspaceId].minX);

        return geometries;
    }

    function scrollingWorkspaceGeometry(workspaceId) {
        return root.scrollingWorkspaceGeometryById[workspaceId] ?? null;
    }

    function workspaceNaturalWidth(workspaceId) {
        const geometry = root.scrollingWorkspaceGeometry(workspaceId);
        if (!geometry)
            return root.workspaceImplicitWidth;
        return Math.min(root.scrollingWorkspaceMaxWidth, Math.max(root.workspaceImplicitWidth, geometry.width));
    }

    readonly property real baseWorkspaceGridWidth: Config.options.overview.columns * root.workspaceImplicitWidth
        + Math.max(0, Config.options.overview.columns - 1) * root.scaledWorkspaceSpacing
    readonly property var desiredWorkspaceRowWidths: {
        const widths = Array(Config.options.overview.rows).fill(root.baseWorkspaceGridWidth);
        for (let rowIndex = 0; rowIndex < Config.options.overview.rows; rowIndex++) {
            let width = Math.max(0, Config.options.overview.columns - 1) * root.scaledWorkspaceSpacing;
            for (let colIndex = 0; colIndex < Config.options.overview.columns; colIndex++) {
                const workspaceId = root.getWorkspaceInCell(rowIndex, colIndex);
                width += root.workspaceNaturalWidth(workspaceId);
            }
            widths[rowIndex] = width;
        }
        return widths;
    }

    readonly property real maxWorkspaceGridWidth: {
        const panelWidth = root.panelWindow?.width ?? root.baseWorkspaceGridWidth;
        const outerMargins = Appearance.sizes.elevationMargin * 2 + Style.spaceReal(Config.options.overview.backgroundPadding) * 2;
        return Math.max(root.baseWorkspaceGridWidth, panelWidth - outerMargins);
    }

    function workspaceRowExpansionScale(rowIndex) {
        const desiredWidth = root.desiredWorkspaceRowWidths[rowIndex] ?? root.baseWorkspaceGridWidth;
        const desiredExpansion = desiredWidth - root.baseWorkspaceGridWidth;
        if (desiredExpansion <= 0)
            return 1;
        const availableExpansion = Math.max(0, root.maxWorkspaceGridWidth - root.baseWorkspaceGridWidth);
        return Math.min(1, availableExpansion / desiredExpansion);
    }

    function workspaceDisplayWidth(workspaceId) {
        const naturalWidth = root.workspaceNaturalWidth(workspaceId);
        const rowIndex = root.getWorkspaceRow(workspaceId);
        return root.workspaceImplicitWidth
            + (naturalWidth - root.workspaceImplicitWidth) * root.workspaceRowExpansionScale(rowIndex);
    }

    function workspaceRowWidth(rowIndex) {
        let width = Math.max(0, Config.options.overview.columns - 1) * root.scaledWorkspaceSpacing;
        for (let colIndex = 0; colIndex < Config.options.overview.columns; colIndex++)
            width += root.workspaceDisplayWidth(root.getWorkspaceInCell(rowIndex, colIndex));
        return width;
    }

    readonly property real normalWorkspaceGridWidth: {
        let width = root.baseWorkspaceGridWidth;
        for (let rowIndex = 0; rowIndex < Config.options.overview.rows; rowIndex++) {
            if (Config.options.overview.hideEmptyRows && root.rowsWithContent && !root.rowsWithContent.has(rowIndex))
                continue;
            width = Math.max(width, root.workspaceRowWidth(rowIndex));
        }
        return width;
    }

    function workspaceXOffset(rowIndex, colIndex) {
        let offset = Math.max(0, (root.normalWorkspaceGridWidth - root.workspaceRowWidth(rowIndex)) / 2);
        for (let index = 0; index < colIndex; index++) {
            const workspaceId = root.getWorkspaceInCell(rowIndex, index);
            offset += root.workspaceDisplayWidth(workspaceId) + root.scaledWorkspaceSpacing;
        }
        return offset;
    }

    function workspaceHorizontalScale(workspaceId) {
        const geometry = root.scrollingWorkspaceGeometry(workspaceId);
        if (!geometry)
            return 1;
        const availableWidth = Math.min(root.workspaceNaturalWidth(workspaceId), root.workspaceDisplayWidth(workspaceId));
        return Math.min(1, availableWidth / geometry.width);
    }

    function workspaceContentOffsetX(workspaceId) {
        const geometry = root.scrollingWorkspaceGeometry(workspaceId);
        const workspaceWidth = root.workspaceDisplayWidth(workspaceId);
        const scale = root.workspaceHorizontalScale(workspaceId);
        const contentWidth = geometry ? geometry.width * scale : root.workspaceImplicitWidth;
        const inset = Math.max(0, (workspaceWidth - contentWidth) / 2);
        return inset - (geometry?.minX ?? 0) * scale;
    }

    // Topmost tiled window preview under a point in windowSpace, used as a swap target.
    function tiledWindowAt(point, workspaceId, excludeAddress) {
        let best = null;
        for (let i = 0; i < windowRepeater.count; i++) {
            const item = windowRepeater.itemAt(i);
            if (!item || !item.visible || item.address === excludeAddress)
                continue;
            if (item.windowData?.floating || (item.windowData?.workspace?.id ?? -1) !== workspaceId)
                continue;
            if (point.x < item.x || point.x > item.x + item.width || point.y < item.y || point.y > item.y + item.height)
                continue;
            if (!best || item.z > best.z)
                best = item;
        }
        return best;
    }

    // Swaps and floating moves inside a workspace emit no movewindow event, so refresh explicitly.
    function refreshAfterRearrange() {
        HyprlandData.scheduleUpdates(true, false, false, false, false);
    }

    function specialWindowZ(win) {
        const pinned = win?.pinned ? 200000 : 0;
        const floating = win?.floating ? 100000 : 0;
        const focus = 10000 - (win?.focusHistoryID ?? 9999);
        return pinned + floating + focus;
    }

    function specialWorkspaceGeometry(name, monitorId) {
        const trimmedName = `${name ?? ""}`.trim();
        const currentMonitorId = monitorId ?? -1;
        let minX = null;
        let minY = null;
        let maxX = null;
        let maxY = null;

        for (const addr in windowByAddress) {
            const win = windowByAddress[addr];
            if ((win?.monitor ?? -1) !== currentMonitorId)
                continue;
            if (root.specialWorkspaceName(win) !== trimmedName)
                continue;

            const atX = win?.at?.[0];
            const atY = win?.at?.[1];
            const width = win?.size?.[0];
            const height = win?.size?.[1];
            if (!Number.isFinite(atX) || !Number.isFinite(atY))
                continue;
            if (!Number.isFinite(width) || !Number.isFinite(height))
                continue;

            minX = minX === null ? atX : Math.min(minX, atX);
            minY = minY === null ? atY : Math.min(minY, atY);
            maxX = maxX === null ? (atX + width) : Math.max(maxX, atX + width);
            maxY = maxY === null ? (atY + height) : Math.max(maxY, atY + height);
        }

        return {
            x: minX,
            y: minY,
            width: (minX !== null && maxX !== null) ? Math.max(1, maxX - minX) : null,
            height: (minY !== null && maxY !== null) ? Math.max(1, maxY - minY) : null
        };
    }

    // Calculate which rows have windows or current workspace
    property var rowsWithContent: {
        if (!Config.options.overview.hideEmptyRows) return null;

        let rows = new Set();
        const firstWorkspace = root.workspaceGroup * root.workspacesShown + 1 + workspaceOffset;
        const lastWorkspace = (root.workspaceGroup + 1) * root.workspacesShown + workspaceOffset;

        // Add row containing current workspace
        const currentWorkspace = effectiveActiveWorkspaceId;
        if (currentWorkspace >= firstWorkspace && currentWorkspace <= lastWorkspace) {
            rows.add(getWorkspaceRow(currentWorkspace));
        }

        if (selectedWorkspaceId >= firstWorkspace && selectedWorkspaceId <= lastWorkspace)
            rows.add(getWorkspaceRow(selectedWorkspaceId))

        // Add rows with windows
        for (let addr in windowByAddress) {
            const win = windowByAddress[addr];
            const wsId = win?.workspace?.id;
            if (wsId >= firstWorkspace && wsId <= lastWorkspace) {
                const rowIndex = getWorkspaceRow(wsId);
                rows.add(rowIndex);
            }
        }

        return rows;
    }

    implicitWidth: overviewBackground.implicitWidth + Appearance.sizes.elevationMargin * 2
    implicitHeight: overviewBackground.implicitHeight + Appearance.sizes.elevationMargin * 2

    property Component windowComponent: OverviewWindow {}
    property list<OverviewWindow> windowWidgets: []

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!GlobalStates.overviewOpen || !root.useEventPreviewRefresh)
                return;

            const eventName = `${event?.name ?? event?.event ?? event?.type ?? ""}`;
            if (eventName === "closewindow" || eventName === "openwindow" || eventName === "movewindow") {
                root.previewRecaptureToken += 1;
            }
        }
    }

    Common.StyledRectangularShadow {
        target: overviewBackground
    }
    Rectangle { // Background
        id: overviewBackground
        property real padding: Config.options.overview.backgroundPadding
        anchors.fill: parent
        anchors.margins: Appearance.sizes.elevationMargin

        implicitWidth: contentLayout.implicitWidth + Style.spaceReal(padding) * 2
        implicitHeight: contentLayout.implicitHeight + Style.spaceReal(padding) * 2
        radius: Style.cornerRadius
        clip: true
        color: Common.Color.launcher.background
        border.width: Math.max(1, Style.space(2))
        border.color: Common.Color.launcher.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: mouse => mouse.accepted = true
        }

        ColumnLayout { // Workspaces
            id: contentLayout

            z: root.workspaceZ
            anchors.centerIn: parent
            spacing: root.scaledWorkspaceSpacing
            ColumnLayout {
                id: workspaceColumnLayout
                spacing: root.scaledWorkspaceSpacing

                Repeater {
                    model: Config.options.overview.rows
                    delegate: RowLayout {
                    id: row
                    property int rowIndex: index
                    spacing: root.scaledWorkspaceSpacing
                    visible: !Config.options.overview.hideEmptyRows ||
                             (root.rowsWithContent && root.rowsWithContent.has(rowIndex))
                    Layout.preferredHeight: visible ? implicitHeight : 0
                    Layout.alignment: Qt.AlignHCenter

                    Repeater { // Workspace repeater
                        model: Config.options.overview.columns
                        Rectangle { // Workspace
                            id: workspace
                            property int colIndex: index
                            property int workspaceValue: root.getWorkspaceInCell(rowIndex, colIndex)
                            property bool showWallpaper: root.hasEmptyWorkspaceWallpaper
                            property bool hasWindows: root.workspaceHasWindows(workspaceValue)
                            property color defaultWorkspaceColor: "transparent"
                            property color hoveredWorkspaceColor: root.workspaceHoverFill
                            property color hoveredBorderColor: root.activeBorderColor
                            property bool hoveredWhileDragging: false

                            implicitWidth: root.workspaceDisplayWidth(workspaceValue)
                            implicitHeight: root.workspaceImplicitHeight
                            color: (showWallpaper || (!root.workspaceHasWindows(workspaceValue) && !hoveredWhileDragging))
                                ? "transparent"
                                : (hoveredWhileDragging ? hoveredWorkspaceColor : defaultWorkspaceColor)
                            radius: Style.cornerRadius
                            border.width: hoveredWhileDragging ? Math.max(1, Style.space(1)) : 0
                            border.color: hoveredWhileDragging
                                ? hoveredBorderColor
                                : "transparent"

                            Image {
                                id: workspaceWallpaper
                                visible: workspace.showWallpaper
                                anchors.fill: parent
                                source: root.wallpaperSource(root.emptyWorkspaceWallpaperPath)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                smooth: true
                                mipmap: true
                                layer.enabled: workspace.showWallpaper
                                layer.smooth: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: workspaceWallpaperMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }
                            }

                            Item {
                                id: workspaceWallpaperMask
                                anchors.fill: parent
                                visible: false
                                layer.enabled: true
                                layer.smooth: true
                                Rectangle {
                                    anchors.fill: parent
                                    radius: workspace.radius
                                }
                            }

                            Rectangle {
                                visible: workspace.showWallpaper
                                anchors.fill: parent
                                radius: parent.radius
                                color: ColorUtils.applyAlpha(
                                    workspace.hoveredWhileDragging ? workspace.hoveredWorkspaceColor : workspace.defaultWorkspaceColor,
                                    workspace.hoveredWhileDragging
                                        ? Math.min(0.20, root.emptyWorkspaceWallpaperOverlayOpacity + 0.06)
                                        : root.emptyWorkspaceWallpaperOverlayOpacity
                                )
                            }

                            Common.StyledText {
                                anchors.centerIn: parent
                                visible: !workspace.showWallpaper && !workspace.hasWindows
                                text: workspaceValue
                                font {
                                    pixelSize: root.workspaceNumberSize * root.overviewScale
                                    weight: Font.DemiBold
                                    family: Style.font.family
                                }
                                color: ColorUtils.applyAlpha(Common.Color.launcher.text, 0.28)
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            MouseArea {
                                id: workspaceArea
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                onClicked: {
                                    if (root.draggingTargetWorkspace === -1) {
                                        GlobalStates.overviewOpen = false
                                        if (Hyprland.usingLua) {
                                            Hyprland.dispatch(`hl.dsp.focus({workspace = '${workspaceValue}'})`);
                                        } else {
                                            Hyprland.dispatch(`workspace ${workspaceValue}`)
                                        }
                                    }
                                }
                            }

                            DropArea {
                                anchors.fill: parent
                                onEntered: {
                                    root.draggingTargetWorkspace = workspaceValue
                                    root.draggingTargetSpecialWorkspace = ""
                                    if (root.draggingFromWorkspace == root.draggingTargetWorkspace) return;
                                    hoveredWhileDragging = true
                                }
                                onExited: {
                                    hoveredWhileDragging = false
                                    if (root.draggingTargetWorkspace == workspaceValue) root.draggingTargetWorkspace = -1
                                }
                            }

                        }
                    }
                    }
                }
            }

            Item {
                visible: root.showSpecialWorkspaces
                implicitWidth: 1
                implicitHeight: root.specialStripGap
            }

            Item {
                id: specialWorkspaceSection
                visible: root.showSpecialWorkspaces
                implicitWidth: root.specialSectionWidth
                implicitHeight: root.specialStripHeight

                Rectangle {
                    anchors.fill: parent
                    radius: Style.cornerRadius
                    color: root.specialPanelFill
                    border.width: Style.normalBorderWidth
                    border.color: Common.Color.launcher.border

                    Common.StyledText {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: root.specialStripPadding
                        anchors.topMargin: root.specialStripPadding
                        text: "Special Workspaces"
                        font.family: Style.font.family
                        font.pixelSize: root.specialStripTitleHeight
                        font.weight: Font.DemiBold
                        color: Common.Color.launcher.text
                    }

                    Grid {
                        id: specialWorkspaceGrid
                        x: root.specialGridOffsetX
                        y: root.specialStripPadding + root.specialStripTitleHeight + root.specialStripTitleGap
                        width: root.specialGridUsedWidth
                        columns: root.effectiveSpecialColumns
                        rowSpacing: root.scaledWorkspaceSpacing
                        columnSpacing: root.scaledWorkspaceSpacing

                        Repeater {
                            model: root.visibleSpecialWorkspaces
                            delegate: Rectangle {
                                id: specialWorkspaceTile
                                required property string modelData
                                property string specialName: modelData
                                property var specialGeometry: root.specialWorkspaceGeometry(specialName, root.monitor?.id)
                                property bool hovered: specialWorkspaceMouseArea.containsMouse
                                property bool dropTarget: root.draggingTargetSpecialWorkspace === specialName
                                property color baseColor: root.specialTileFill
                                property bool hasRenderableGeometry: Number.isFinite(specialGeometry?.width)
                                    && Number.isFinite(specialGeometry?.height)
                                    && specialGeometry.width > 0
                                    && specialGeometry.height > 0
                                property bool showWallpaper: root.hasSpecialEmptyWorkspaceWallpaper
                                property real geometryWidth: hasRenderableGeometry ? specialGeometry.width : Math.max(1, root.workspaceImplicitWidth / root.overviewScale)
                                property real geometryHeight: hasRenderableGeometry ? specialGeometry.height : Math.max(1, root.workspaceImplicitHeight / root.overviewScale)
                                property real fitScale: hasRenderableGeometry ? Math.min(width / geometryWidth, height / geometryHeight) : root.overviewScale
                                property real contentWidth: hasRenderableGeometry ? (geometryWidth * fitScale) : width
                                property real contentHeight: hasRenderableGeometry ? (geometryHeight * fitScale) : height
                                property real contentOffsetX: Math.max(0, (width - contentWidth) / 2)
                                property real contentOffsetY: Math.max(0, (height - contentHeight) / 2)
                                implicitWidth: root.specialWorkspaceTileWidth
                                implicitHeight: root.specialWorkspaceTileHeight
                                radius: Style.cornerRadius
                                clip: true
                                color: showWallpaper
                                    ? "transparent"
                                    : (dropTarget ? root.specialDropFill : (hovered ? root.specialTileHoverFill : baseColor))
                                border.width: dropTarget ? Math.max(1, Style.space(2)) : Style.controlBorderWidth(false, hovered)
                                border.color: dropTarget
                                    ? root.activeBorderColor
                                    : Style.controlBorder(false, hovered, Common.Color.foreground, Common.Color.accent)

                                Image {
                                    visible: specialWorkspaceTile.showWallpaper
                                    anchors.fill: parent
                                    source: root.wallpaperSource(root.specialEmptyWorkspaceWallpaperPath)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                    mipmap: true
                                }

                                Rectangle {
                                    visible: specialWorkspaceTile.showWallpaper
                                    anchors.fill: parent
                                    radius: parent.radius
                                    color: ColorUtils.applyAlpha(
                                        specialWorkspaceTile.dropTarget
                                            ? root.specialDropFill
                                            : (specialWorkspaceTile.hovered ? root.specialTileHoverFill : specialWorkspaceTile.baseColor),
                                        specialWorkspaceTile.dropTarget
                                            ? Math.min(0.42, root.emptyWorkspaceWallpaperOverlayOpacity + 0.18)
                                            : (specialWorkspaceTile.hovered
                                                ? Math.min(0.34, root.emptyWorkspaceWallpaperOverlayOpacity + 0.10)
                                                : root.emptyWorkspaceWallpaperOverlayOpacity)
                                    )
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    z: 2
                                    height: root.specialTileLabelHeight
                                    radius: parent.radius
                                    color: Common.Color.launcher.background

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        height: Style.spacing.hairline
                                        color: Common.Color.launcher.border
                                    }

                                    Common.StyledText {
                                        anchors.fill: parent
                                        anchors.leftMargin: root.specialTileLabelPadding
                                        anchors.rightMargin: root.specialTileLabelPadding
                                        text: root.specialWorkspaceLabel(specialWorkspaceTile.specialName)
                                        elide: Text.ElideRight
                                        font.family: Style.font.family
                                        font.pixelSize: Style.font.bodySmall
                                        color: Common.Color.launcher.text
                                        horizontalAlignment: Text.AlignLeft
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                }

                                MouseArea {
                                    id: specialWorkspaceMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton
                                    onClicked: {
                                        if (root.draggingTargetWorkspace === -1 && !root.draggingTargetSpecialWorkspace) {
                                            GlobalStates.overviewOpen = false;
                                            if (Hyprland.usingLua) {
                                                Hyprland.dispatch(`hl.dsp.workspace.toggle_special('${specialWorkspaceTile.specialName}')`);
                                            } else {
                                                Hyprland.dispatch(`togglespecialworkspace ${specialWorkspaceTile.specialName}`);
                                            }
                                        }
                                    }
                                }

                                DropArea {
                                    anchors.fill: parent
                                    onEntered: {
                                        root.draggingTargetWorkspace = -1;
                                        root.draggingTargetSpecialWorkspace = specialWorkspaceTile.specialName;
                                    }
                                    onExited: {
                                        if (root.draggingTargetSpecialWorkspace === specialWorkspaceTile.specialName)
                                            root.draggingTargetSpecialWorkspace = "";
                                    }
                                }

                                Item {
                                    id: specialWorkspaceContent
                                    x: specialWorkspaceTile.contentOffsetX
                                    y: specialWorkspaceTile.contentOffsetY
                                    width: specialWorkspaceTile.contentWidth
                                    height: specialWorkspaceTile.contentHeight
                                    clip: true

                                    Repeater {
                                        model: ScriptModel {
                                            values: {
                                                if (!specialWorkspaceTile.hasRenderableGeometry)
                                                    return [];
                                                return ToplevelManager.toplevels.values.filter((toplevel) => {
                                                    const address = `0x${toplevel.HyprlandToplevel.address}`;
                                                    const win = windowByAddress[address];
                                                    if ((win?.monitor ?? -1) !== (root.monitor?.id ?? -1))
                                                        return false;
                                                    return root.specialWorkspaceName(win) === specialWorkspaceTile.specialName;
                                                }).sort((a, b) => {
                                                    const addrA = `0x${a.HyprlandToplevel.address}`;
                                                    const addrB = `0x${b.HyprlandToplevel.address}`;
                                                    return addrA.localeCompare(addrB);
                                                });
                                            }
                                        }
                                        delegate: OverviewWindow {
                                            id: specialWindow
                                            required property var modelData
                                            required property int index
                                            property var address: `0x${modelData.HyprlandToplevel.address}`
                                            property int monitorId: windowData?.monitor
                                            property var monitor: HyprlandData.monitors.find(m => m.id === monitorId)
                                            property Item homeParent: specialWorkspaceContent
                                            appLibrary: root.appLibrary
                                            windowData: windowByAddress[address]
                                            selected: address === root.selectedWindowAddress
                                            toplevel: modelData
                                            monitorData: monitor
                                            widgetMonitorData: root.monitorData
                                            overviewScale: root.overviewScale
                                            availableWorkspaceWidth: specialWorkspaceContent.width
                                            availableWorkspaceHeight: specialWorkspaceContent.height
                                            positionBaseX: Number.isFinite(specialWorkspaceTile.specialGeometry?.x) ? specialWorkspaceTile.specialGeometry.x : ((monitor?.x ?? 0) + (monitor?.reserved?.[0] ?? 0))
                                            positionBaseY: Number.isFinite(specialWorkspaceTile.specialGeometry?.y) ? specialWorkspaceTile.specialGeometry.y : ((monitor?.y ?? 0) + (monitor?.reserved?.[1] ?? 0))
                                            geometryScaleX: specialWorkspaceTile.fitScale / root.overviewScale
                                            geometryScaleY: specialWorkspaceTile.fitScale / root.overviewScale
                                            xOffset: 0
                                            yOffset: 0
                                            widgetMonitorId: root.monitor.id
                                            recaptureToken: root.previewRecaptureToken
                                            restrictToWorkspace: false
                                            animateSize: false
                                            z: root.specialWindowZ(windowData)

                                            function moveToDragLayer() {
                                                const mapped = specialWindow.mapToItem(specialWindowDragLayer, 0, 0);
                                                specialWindow.suspendPositionAnimation = true;
                                                specialWindow.parent = specialWindowDragLayer;
                                                specialWindow.x = mapped.x;
                                                specialWindow.y = mapped.y;
                                                specialWindow.z = root.windowDraggingZ + 1;
                                                Qt.callLater(() => specialWindow.suspendPositionAnimation = false);
                                            }

                                            function returnToHomeParent() {
                                                specialWindow.suspendPositionAnimation = true;
                                                specialWindow.parent = homeParent;
                                                specialWindow.z = root.specialWindowZ(windowData);
                                                Qt.callLater(() => specialWindow.suspendPositionAnimation = false);
                                            }

                                            MouseArea {
                                                id: specialDragArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                onEntered: hovered = true
                                                onExited: hovered = false
                                                acceptedButtons: Qt.LeftButton
                                                drag.target: parent
                                                onPressed: (mouse) => {
                                                    root.draggingFromWorkspace = -1
                                                    root.draggingTargetSpecialWorkspace = ""
                                                    specialWindow.pressed = true
                                                    specialWindow.dragInProgress = true
                                                    specialWindow.Drag.source = specialWindow
                                                    specialWindow.Drag.hotSpot.x = mouse.x
                                                    specialWindow.Drag.hotSpot.y = mouse.y
                                                    specialWindow.moveToDragLayer()
                                                    specialWindow.Drag.active = true
                                                }
                                                onReleased: {
                                                    const targetWorkspace = root.draggingTargetWorkspace
                                                    const targetSpecialWorkspace = root.draggingTargetSpecialWorkspace
                                                    specialWindow.pressed = false
                                                    specialWindow.Drag.active = false
                                                    specialWindow.dragInProgress = false
                                                    root.draggingFromWorkspace = -1
                                                    root.draggingTargetWorkspace = -1
                                                    root.draggingTargetSpecialWorkspace = ""
                                                    if (targetSpecialWorkspace === root.createSpecialWorkspaceTarget) {
                                                        const createdName = root.nextSpecialWorkspaceName()
                                                        //INFO: From special TO NEW special
                                                        if (Hyprland.usingLua) {
                                                            Hyprland.dispatch(`hl.dsp.window.move({workspace = 'special:${createdName}', follow = false, window = 'address:${specialWindow.windowData?.address}'})`);
                                                        } else {
                                                            Hyprland.dispatch(`movetoworkspacesilent special:${createdName}, address:${specialWindow.windowData?.address}`)
                                                        }
                                                        specialWindow.returnToHomeParent()
                                                        specialWindow.x = specialWindow.initX
                                                        specialWindow.y = specialWindow.initY
                                                    }
                                                    else if (targetSpecialWorkspace && targetSpecialWorkspace !== specialWorkspaceTile.specialName) {
                                                        // Idk
                                                        if (Hyprland.usingLua) {
                                                            Hyprland.dispatch(`hl.dsp.window.move({workspace = 'special:${targetSpecialWorkspace}', follow = false, window = 'address:${specialWindow.windowData?.address}'})`);
                                                        } else {
                                                            Hyprland.dispatch(`movetoworkspacesilent special:${targetSpecialWorkspace}, address:${specialWindow.windowData?.address}`)
                                                        }
                                                        specialWindow.returnToHomeParent()
                                                        specialWindow.x = specialWindow.initX
                                                        specialWindow.y = specialWindow.initY
                                                    }
                                                    else if (targetWorkspace !== -1) {
                                                        //INFO: From Special TO Normal workspace
                                                        if (Hyprland.usingLua) {
                                                            Hyprland.dispatch(`hl.dsp.window.move({workspace = '${targetWorkspace}', follow = false, window = 'address:${specialWindow.windowData?.address}'})`);
                                                        } else {
                                                            Hyprland.dispatch(`movetoworkspacesilent ${targetWorkspace}, address:${specialWindow.windowData?.address}`)
                                                        }
                                                        specialWindow.returnToHomeParent()
                                                        specialWindow.x = specialWindow.initX
                                                        specialWindow.y = specialWindow.initY
                                                    }
                                                    else {
                                                        specialWindow.returnToHomeParent()
                                                        specialWindow.x = specialWindow.initX
                                                        specialWindow.y = specialWindow.initY
                                                    }
                                                }
                                                onClicked: (event) => {
                                                    if (!windowData)
                                                        return;
                                                    if (event.button === Qt.LeftButton) {
                                                        GlobalStates.overviewOpen = false;
                                                        if (Hyprland.usingLua) {
                                                            Hyprland.dispatch(`hl.dsp.focus({ window = 'address:${windowData.address}' })`);
                                                        } else {
                                                            Hyprland.dispatch(`focuswindow address:${windowData.address}`);
                                                        }
                                                        event.accepted = true;
                                                    }
                                                }

                                                Common.StyledToolTip {
                                                    extraVisibleCondition: false
                                                    alternativeVisibleCondition: specialDragArea.containsMouse && !specialWindow.Drag.active
                                                    text: `${windowData?.title ?? "Unknown"}\n[${windowData?.class ?? "unknown"}] ${windowData?.xwayland ? "[XWayland] " : ""}`
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Rectangle {
                            id: createSpecialWorkspaceTile
                            property bool showWallpaper: root.hasSpecialEmptyWorkspaceWallpaper
                            property bool hovered: createSpecialWorkspaceMouseArea.containsMouse
                            property bool dropTarget: root.draggingTargetSpecialWorkspace === root.createSpecialWorkspaceTarget
                            implicitWidth: root.specialWorkspaceTileWidth
                            implicitHeight: root.specialWorkspaceTileHeight
                            radius: Style.cornerRadius
                            color: showWallpaper ? "transparent" : ColorUtils.applyAlpha(
                                dropTarget ? root.specialDropFill : (hovered ? root.specialTileHoverFill : root.specialTileFill),
                                1
                            )
                            border.width: dropTarget ? Math.max(1, Style.space(2)) : Style.controlBorderWidth(false, hovered)
                            border.color: dropTarget
                                ? root.activeBorderColor
                                : Style.controlBorder(false, hovered, Common.Color.foreground, Common.Color.accent)

                            Image {
                                visible: createSpecialWorkspaceTile.showWallpaper
                                anchors.fill: parent
                                source: root.wallpaperSource(root.specialEmptyWorkspaceWallpaperPath)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                smooth: true
                                mipmap: true
                            }

                            Rectangle {
                                visible: createSpecialWorkspaceTile.showWallpaper
                                anchors.fill: parent
                                radius: parent.radius
                                color: ColorUtils.applyAlpha(
                                    createSpecialWorkspaceTile.dropTarget ? root.specialDropFill : (createSpecialWorkspaceTile.hovered ? root.specialTileHoverFill : root.specialTileFill),
                                    createSpecialWorkspaceTile.dropTarget
                                        ? Math.min(0.28, root.emptyWorkspaceWallpaperOverlayOpacity + 0.08)
                                        : (createSpecialWorkspaceTile.hovered
                                            ? Math.min(0.34, root.emptyWorkspaceWallpaperOverlayOpacity + 0.10)
                                            : root.emptyWorkspaceWallpaperOverlayOpacity)
                                )
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: Style.spacing.xs

                                Common.StyledText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: !createSpecialWorkspaceTile.showWallpaper
                                    text: createSpecialWorkspaceTile.dropTarget ? "Release" : "+"
                                    font.family: Style.font.family
                                    font.pixelSize: createSpecialWorkspaceTile.dropTarget
                                        ? Style.font.title
                                        : Style.font.displayLarge
                                    font.weight: Font.DemiBold
                                    color: ColorUtils.applyAlpha(Common.Color.foreground, 0.92)
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                Common.StyledText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: !createSpecialWorkspaceTile.showWallpaper
                                    text: "New special"
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.bodySmall
                                    color: ColorUtils.applyAlpha(Common.Color.foreground, 0.72)
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }

                            MouseArea {
                                id: createSpecialWorkspaceMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton
                                onClicked: {
                                    const createdName = root.nextSpecialWorkspaceName();
                                    GlobalStates.overviewOpen = false;
                                    if (Hyprland.usingLua) {
                                        Hyprland.dispatch(`hl.dsp.workspace.toggle_special('${createdName}')`);
                                    } else {
                                        Hyprland.dispatch(`togglespecialworkspace ${createdName}`);
                                    }
                                }
                            }

                            DropArea {
                                anchors.fill: parent
                                onEntered: {
                                    root.draggingTargetWorkspace = -1;
                                    root.draggingTargetSpecialWorkspace = root.createSpecialWorkspaceTarget;
                                }
                                onExited: {
                                    if (root.draggingTargetSpecialWorkspace === root.createSpecialWorkspaceTarget)
                                        root.draggingTargetSpecialWorkspace = "";
                                }
                            }
                        }
                    }
                }
            }
        }

        Item { // Windows & focused workspace indicator
            id: windowSpace
            anchors.centerIn: parent
            implicitWidth: contentLayout.implicitWidth
            implicitHeight: contentLayout.implicitHeight

            WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const deltaY = event.angleDelta.y;
                    if (!deltaY)
                        return;
                    root.stepWorkspace(deltaY > 0 ? -1 : 1);
                    event.accepted = true;
                }
            }

            Repeater { // Window repeater
                id: windowRepeater
                model: ScriptModel {
                    values: {
                        return ToplevelManager.toplevels.values.filter((toplevel) => {
                            const address = `0x${toplevel.HyprlandToplevel.address}`
                            var win = windowByAddress[address]
                            if (root.isSpecialWorkspace(win))
                                return false;
                            const minWorkspace = root.workspaceGroup * root.workspacesShown + 1 + workspaceOffset;
                            const maxWorkspace = (root.workspaceGroup + 1) * root.workspacesShown + workspaceOffset;
                            const inWorkspaceGroup = (minWorkspace <= win?.workspace?.id && win?.workspace?.id <= maxWorkspace)
                            return inWorkspaceGroup;
                        }).sort((a, b) => {
                            // Proper stacking order based on Hyprland's window properties
                            const addrA = `0x${a.HyprlandToplevel.address}`
                            const addrB = `0x${b.HyprlandToplevel.address}`
                            const winA = windowByAddress[addrA]
                            const winB = windowByAddress[addrB]

                            // 1. Pinned windows are always on top
                            if (winA?.pinned !== winB?.pinned) {
                                return winA?.pinned ? 1 : -1
                            }

                            // 2. Floating windows above tiled windows
                            if (winA?.floating !== winB?.floating) {
                                return winA?.floating ? 1 : -1
                            }

                            // 3. Within same category, sort by focus history
                            // Lower focusHistoryID = more recently focused = higher in stack
                            return (winB?.focusHistoryID ?? 0) - (winA?.focusHistoryID ?? 0)
                        })
                    }
                }
                delegate: OverviewWindow {
                    id: window
                    required property var modelData
                    required property int index
                    property int monitorId: windowData?.monitor
                    property var monitor: HyprlandData.monitors.find(m => m.id === monitorId)
                    property var address: `0x${modelData.HyprlandToplevel.address}`
                    appLibrary: root.appLibrary
                    windowData: windowByAddress[address]
                    selected: address === root.selectedWindowAddress
                    toplevel: modelData
                    monitorData: monitor
                    widgetMonitorData: root.monitorData
                    overviewScale: root.overviewScale
                    availableWorkspaceWidth: root.workspaceDisplayWidth(windowData?.workspace?.id)
                    availableWorkspaceHeight: root.workspaceImplicitHeight
                    widgetMonitorId: root.monitor.id
                    recaptureToken: root.previewRecaptureToken
                    dropTarget: root.dropTargetWindow === window

                    KeyBadge {
                        readonly property int slotIndex: root.windowsByWorkspace[window.windowData?.workspace?.id]
                            ?.findIndex(w => w.address === window.address) ?? -1
                        keyText: slotIndex >= 0 && slotIndex < 9 ? String(slotIndex + 1) : ""
                        highlighted: window.selected
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 5
                    }

                    property bool atInitPosition: (initX == x && initY == y)

                    property int workspaceColIndex: root.getWorkspaceColumn(windowData?.workspace.id)
                    property int workspaceRowIndex: root.getWorkspaceRow(windowData?.workspace.id)
                    geometryScaleX: window.widthRatio * root.workspaceHorizontalScale(windowData?.workspace?.id)
                    positionOffsetX: root.workspaceContentOffsetX(windowData?.workspace?.id)
                    clampPositionX: !root.scrollingWorkspaceGeometry(windowData?.workspace?.id)
                    xOffset: root.workspaceXOffset(workspaceRowIndex, workspaceColIndex)
                    yOffset: (root.workspaceImplicitHeight + root.scaledWorkspaceSpacing) * root.compactWorkspaceRow(workspaceRowIndex)

                    Timer {
                        id: updateWindowPosition
                        interval: Config.options.hacks.arbitraryRaceConditionDelay
                        repeat: false
                        running: false
                        onTriggered: window.restoreGeometryBinding()
                    }

                    // Dragging assigns x/y, which breaks the initX/initY bindings.
                    function restoreGeometryBinding() {
                        window.x = Qt.binding(() => window.initX)
                        window.y = Qt.binding(() => window.initY)
                    }

                    function updateDropHint(point) {
                        const id = windowData?.workspace?.id
                        const target = root.tiledWindowAt(point, id, window.address)
                        root.dropTargetWindow = target
                        root.dropZone = ""
                        if (!target)
                            return
                        const layout = HyprlandData.workspaceById[id]?.tiledLayout
                        const y = (point.y - target.y) / target.height
                        if (Hyprland.usingLua && (layout === "scrolling" || layout === "dwindle")
                                && (y < 0.33 || y > 0.67))
                            root.dropZone = y < 0.33 ? "above" : "below"
                        else
                            root.dropZone = windowData.floating ? "tile" : "swap"
                    }

                    function stackAt(target, zone, cursorX, cursorY) {
                        const dest = target.windowData
                        const above = zone === "above"
                        // Scrolling appends to the column. Move back up to the requested row.
                        const rows = root.windows.filter(w => !w.floating && !w.hidden
                            && w.workspace.id === dest.workspace.id && w.address !== window.address
                            && Math.abs(w.at[0] - dest.at[0]) < 3
                            && (w.at[1] > dest.at[1] || (above && w.address === dest.address)))
                            .sort((a, b) => b.at[1] - a.at[1])
                            .map(w => "'address:" + w.address + "'").join(",")
                        Hyprland.dispatch(`function()
                            local src, dst = 'address:${window.address}', 'address:${target.address}'
                            local a, b = hl.get_window(src), hl.get_window(dst)
                            if not a or not b or b.floating or a.workspace.id ~= b.workspace.id then return end
                            local layout = b.workspace.tiled_layout
                            if layout ~= 'scrolling' and layout ~= 'dwindle' then return end
                            local old = hl.get_active_workspace().id
                            local d, w = hl.dispatch, hl.dsp.window
                            d(w.float({window=src, action='on'}))
                            d(hl.dsp.focus({window=dst}))
                            if layout == 'dwindle' then d(hl.dsp.layout('preselect ${above ? "u" : "d"}')) end
                            d(w.float({window=src, action='off'}))
                            if layout == 'scrolling' and not a.floating then
                                d(hl.dsp.focus({window=src}))
                                d(hl.dsp.layout('consume_or_expel prev'))
                                for _, row in ipairs({${rows}}) do d(w.swap({window=src, target=row})) end
                            end
                            if old ~= b.workspace.id then d(hl.dsp.focus({workspace=tostring(old)})) end
                            d(hl.dsp.cursor.move({x=${cursorX}, y=${cursorY}}))
                        end`)
                    }

                    function rearrangeInWorkspace(target, zone, cursorPoint) {
                        const address = window.windowData?.address
                        const cursorX = Math.round(cursorPoint.x + (root.monitorData?.x ?? 0))
                        const cursorY = Math.round(cursorPoint.y + (root.monitorData?.y ?? 0))
                        if (target && (zone === "above" || zone === "below")) {
                            window.stackAt(target, zone, cursorX, cursorY)
                        } else if (window.windowData?.floating && !target) {
                            //INFO: Move floating window within its workspace
                            const dx = Math.round((window.x - window.initX) / (root.overviewScale * window.geometryScaleX))
                            const dy = Math.round((window.y - window.initY) / (root.overviewScale * window.geometryScaleY))
                            if (dx === 0 && dy === 0) {
                                window.restoreGeometryBinding()
                                return
                            }
                            if (Hyprland.usingLua) {
                                Hyprland.dispatch(`hl.dsp.window.move({x = ${dx}, y = ${dy}, relative = true, window = 'address:${address}'})`);
                            } else {
                                Hyprland.dispatch(`movewindowpixel ${dx} ${dy},address:${address}`)
                            }
                        } else {
                            if (!target) {
                                window.restoreGeometryBinding()
                                return
                            }
                            if (window.windowData.floating)
                                Hyprland.dispatch(Hyprland.usingLua
                                    ? `hl.dsp.window.float({action = 'off', window = 'address:${address}'})`
                                    : `settiled address:${address}`)
                            if (Hyprland.usingLua) {
                                Hyprland.dispatch(`function() hl.dispatch(hl.dsp.window.swap({window = 'address:${address}', target = 'address:${target.windowData?.address}'})); hl.dispatch(hl.dsp.cursor.move({x = ${cursorX}, y = ${cursorY}})) end`);
                            } else {
                                Hyprland.dispatch(`focuswindow address:${address}`)
                                Hyprland.dispatch(`swapwindow address:${target.windowData?.address}`)
                                Hyprland.dispatch(`movecursor ${cursorX} ${cursorY}`)
                            }
                        }
                        root.refreshAfterRearrange()
                        updateWindowPosition.restart()
                    }

                    z: !atInitPosition
                        ? root.windowDraggingZ
                        : (selected ? root.windowDraggingZ - 1 : root.windowZ + index)
                    Drag.hotSpot.x: targetWindowWidth / 2
                    Drag.hotSpot.y: targetWindowHeight / 2
                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: hovered = true
                        onExited: hovered = false
                        acceptedButtons: Qt.LeftButton
                        drag.target: parent
                        onPressed: (mouse) => {
                            root.draggingFromWorkspace = windowData?.workspace.id
                            root.draggingTargetSpecialWorkspace = ""
                            window.pressed = true
                            window.Drag.active = true
                            window.Drag.source = window
                            window.Drag.hotSpot.x = mouse.x
                            window.Drag.hotSpot.y = mouse.y
                        }
                        onPositionChanged: (mouse) => {
                            if (drag.active)
                                window.updateDropHint(dragArea.mapToItem(windowSpace, mouse.x, mouse.y))
                        }
                        onCanceled: {
                            window.pressed = false
                            window.Drag.active = false
                            root.clearDropHint()
                            root.draggingFromWorkspace = -1
                            root.draggingTargetWorkspace = -1
                            root.draggingTargetSpecialWorkspace = ""
                            window.restoreGeometryBinding()
                        }
                        onReleased: (mouse) => {
                            const targetWorkspace = root.draggingTargetWorkspace
                            const targetSpecialWorkspace = root.draggingTargetSpecialWorkspace
                            const target = root.dropTargetWindow
                            const zone = root.dropZone
                            const cursorPoint = dragArea.mapToItem(null, mouse.x, mouse.y)
                            window.pressed = false
                            window.Drag.active = false
                            root.draggingFromWorkspace = -1
                            root.draggingTargetWorkspace = -1
                            root.draggingTargetSpecialWorkspace = ""
                            root.clearDropHint()
                            if (targetSpecialWorkspace === root.createSpecialWorkspaceTarget) {
                                const createdName = root.nextSpecialWorkspaceName()
                                //INFO: From normal TO special
                                if (Hyprland.usingLua) {
                                    Hyprland.dispatch(`hl.dsp.window.move({workspace = 'special:${createdName}', follow = false, window = 'address:${window.windowData?.address}'})`);
                                } else {
                                    Hyprland.dispatch(`movetoworkspacesilent special:${createdName}, address:${window.windowData?.address}`)
                                }
                                updateWindowPosition.restart()
                            }
                            else if (targetSpecialWorkspace && targetSpecialWorkspace !== root.specialWorkspaceName(windowData)) {
                                // Idk
                                if (Hyprland.usingLua) {
                                    Hyprland.dispatch(`hl.dsp.window.move({workspace = 'special:${targetSpecialWorkspace}', follow = false, window = 'address:${window.windowData?.address}'})`);
                                } else {
                                    Hyprland.dispatch(`movetoworkspacesilent special:${targetSpecialWorkspace}, address:${window.windowData?.address}`)
                                }
                                updateWindowPosition.restart()
                            }
                            else if (targetWorkspace !== -1 && targetWorkspace !== windowData?.workspace.id) {
                                //INFO: From normal TO normal
                                if (Hyprland.usingLua) {
                                    Hyprland.dispatch(`hl.dsp.window.move({workspace = '${targetWorkspace}', follow = false, window = 'address:${window.windowData?.address}'})`);
                                } else {
                                    Hyprland.dispatch(`movetoworkspacesilent ${targetWorkspace}, address:${window.windowData?.address}`)
                                }
                                updateWindowPosition.restart()
                            }
                            else if (target || targetWorkspace !== -1) {
                                window.rearrangeInWorkspace(target, zone, cursorPoint)
                            }
                            else {
                                window.restoreGeometryBinding()
                            }
                        }
                        onClicked: (event) => {
                            if (!windowData) return;

                            if (event.button === Qt.LeftButton) {
                                GlobalStates.overviewOpen = false
                                if (Hyprland.usingLua) {
                                    Hyprland.dispatch(`hl.dsp.focus({ window = 'address:${windowData.address}' })`);
                                } else {
                                    Hyprland.dispatch(`focuswindow address:${windowData.address}`)
                                }
                                event.accepted = true
                            }
                        }

                        Common.StyledToolTip {
                            extraVisibleCondition: false
                            alternativeVisibleCondition: dragArea.containsMouse && !window.Drag.active
                            text: `${windowData?.title ?? "Unknown"}\n[${windowData?.class ?? "unknown"}] ${windowData?.xwayland ? "[XWayland] " : ""}`
                        }
                    }
                }
            }

            Rectangle {
                id: dropHint
                objectName: "dropHint"
                readonly property var tile: root.dropTargetWindow
                readonly property bool split: root.dropZone === "above" || root.dropZone === "below"
                visible: !!tile && root.dropZone !== ""
                z: root.windowDraggingZ + 2
                x: tile?.x ?? 0
                y: (tile?.y ?? 0) + (root.dropZone === "below" ? height : 0)
                width: tile?.width ?? 0
                height: (tile?.height ?? 0) / (split ? 2 : 1)
                color: ColorUtils.applyAlpha(border.color, 0.32)
                border.width: 2
                border.color: Common.Color.accent
                radius: 5

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, hintText.implicitWidth + 14)
                    height: Math.min(parent.height, 24)
                    radius: 5
                    color: Common.Color.background
                    Text {
                        id: hintText
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: Common.Color.foreground
                        font.pixelSize: 12
                        minimumPixelSize: 8
                        fontSizeMode: Text.Fit
                        text: root.dropZone === "above" ? "↑ Tile above"
                            : root.dropZone === "below" ? "↓ Tile below"
                            : root.dropZone === "tile" ? "Tile" : "Swap"
                    }
                }
            }

            Repeater { // Workspace labels
                model: root.workspacesShown
                delegate: Item {
                    id: workspaceLabel
                    required property int index
                    readonly property int rowIndex: Math.floor(index / Config.options.overview.columns)
                    readonly property int colIndex: index % Config.options.overview.columns
                    readonly property int workspaceValue: root.getWorkspaceInCell(rowIndex, colIndex)
                    readonly property bool isActive: workspaceValue === root.highlightedWorkspace
                    readonly property bool hasWindows: root.workspaceHasWindows(workspaceValue)

                    // Empty workspaces already show the large centred number.
                    visible: (hasWindows || root.workspaceKeys.length > 0) &&
                             (!Config.options.overview.hideEmptyRows ||
                              (root.rowsWithContent?.has(rowIndex) ?? true))
                    x: root.workspaceXOffset(rowIndex, colIndex)
                    y: (root.workspaceImplicitHeight + root.scaledWorkspaceSpacing) * root.compactWorkspaceRow(rowIndex)
                    width: root.workspaceDisplayWidth(workspaceValue)
                    height: root.workspaceImplicitHeight
                    z: root.windowDraggingZ - 1

                    readonly property color lineColor: isActive
                        ? Common.Color.launcher.selectedText
                        : ColorUtils.applyAlpha(Common.Color.launcher.text, 0.75)
                    readonly property real labelGap: Math.round(root.workspaceLabelSize * 0.6)

                    KeyBadge {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        z: 2
                        readonly property string letter: root.workspaceKey(workspaceLabel.workspaceValue)
                        keyText: letter ? letter + " · " + workspaceLabel.workspaceValue : ""
                        highlighted: workspaceLabel.isActive
                    }

                    Rectangle { // Workspace border, broken where the number sits
                        id: workspaceBorder
                        anchors.fill: parent
                        color: "transparent"
                        radius: Style.cornerRadius
                        border.width: root.workspaceBorderThickness
                        border.color: workspaceLabel.lineColor
                        layer.enabled: true
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskInverted: true
                            maskSource: workspaceBorderMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                        }
                    }

                    Item {
                        id: workspaceBorderMask
                        anchors.fill: workspaceBorder
                        visible: false
                        layer.enabled: true
                        layer.smooth: true
                        Rectangle { // Cut-out for the number
                            width: labelText.visible ? labelText.implicitWidth + workspaceLabel.labelGap * 2 : 0
                            height: labelText.implicitHeight
                            x: (parent.width - width) / 2
                            y: parent.height - height / 2
                        }
                    }

                    Common.StyledText {
                        id: labelText
                        visible: !root.workspaceKey(workspaceLabel.workspaceValue)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - Math.round(implicitHeight / 2)
                        text: workspaceLabel.workspaceValue
                        font {
                            pixelSize: root.workspaceLabelSize
                            weight: workspaceLabel.isActive ? Font.Bold : Font.DemiBold
                            family: Style.font.family
                        }
                        color: workspaceLabel.lineColor
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignBottom
                    }
                }
            }

            Rectangle { // Focused workspace indicator
                id: focusedWorkspaceIndicator
                property int activeWorkspaceRowIndex: root.getWorkspaceRow(root.effectiveActiveWorkspaceId)
                property int activeWorkspaceColIndex: root.getWorkspaceColumn(root.effectiveActiveWorkspaceId)
                x: root.workspaceXOffset(activeWorkspaceRowIndex, activeWorkspaceColIndex)
                y: (root.workspaceImplicitHeight + root.scaledWorkspaceSpacing) * root.compactWorkspaceRow(activeWorkspaceRowIndex)
                // Below the windows: themes with an opaque selected background would hide them.
                // The workspace label border above still marks the active workspace.
                z: root.windowZ - 1
                width: root.workspaceDisplayWidth(root.effectiveActiveWorkspaceId)
                height: root.workspaceImplicitHeight
                color: root.workspaceCursorFill
                radius: Style.cornerRadius
                border.width: Math.max(1, Style.space(1))
                border.color: root.activeBorderColor
                Behavior on x {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                Behavior on y {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }

        Item {
            id: specialWindowDragLayer
            anchors.fill: parent
            z: root.windowDraggingZ + 1
        }
    }
}
