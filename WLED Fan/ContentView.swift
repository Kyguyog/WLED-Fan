import SwiftUI
import UIKit
import WebKit

enum Mode: String, CaseIterable, Identifiable {
    case simple = "Simple"
    case web = "Web"
    var id: String { rawValue }
}

private enum PercentagePromptTarget {
    case fan
    case brightness
}

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .detail
    @StateObject private var manager = WLEDManager()
    @StateObject private var webViewCache = WLEDWebViewCache()
    
    @State private var mode: Mode = .simple

    // Fan state
    @State private var fanSpeed: Double = 50
    @State private var isFanAddonEnabled = false
    @State private var isAPModeReachable = false
    @State private var apModeReachabilityTimer: Timer?
    @State private var percentagePromptTarget: PercentagePromptTarget = .brightness
    @State private var percentageInput = ""
    @State private var isShowingPercentagePrompt = false

    // Light state
    @State private var isLightOn: Bool = false
    @State private var brightness: Double = 50
    @State private var selectedColor = Color.red
    @State private var lastColorUserAction: Date = .distantPast
    @State private var lastColorSendDate: Date = .distantPast
    @State private var colorDebounceWorkItem: DispatchWorkItem?
    @State private var isEditingBrightness: Bool = false
    @State private var pollTimer: Timer? = nil

    // Presets
    @State private var presets: [WLEDPre] = []
    @State private var activePresetID: Int? = nil

    // UI
    @State private var showingSettings = false
    
    @State private var lightDebounceWorkItem: DispatchWorkItem?
    @State private var isLightUpdating = false
    @State private var lastLightUserAction: Date = .distantPast

    private var shouldShowFanControls: Bool {
        isFanAddonEnabled || manager.selectedDevice?.showFanControlsOverride == true
    }

    private var percentageInputIsValid: Bool {
        guard let value = Int(percentageInput) else { return false }
        return (0...100).contains(value)
    }

    private var percentagePromptTitle: String {
        percentagePromptTarget == .fan ? "Set Fan Speed" : "Set Brightness"
    }

    private var userBrightness: Binding<Double> {
        Binding(
            get: { brightness },
            set: { setBrightnessFromUser($0) }
        )
    }

    private var userLightPower: Binding<Bool> {
        Binding(
            get: { isLightOn },
            set: { setLightPowerFromUser($0) }
        )
    }

    private var userColorSelection: Binding<Color> {
        Binding(
            get: { selectedColor },
            set: { color in
                selectedColor = color
                lastColorUserAction = Date()
                scheduleColorSend()
            }
        )
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $preferredCompactColumn) {
            DeviceSidebar(manager: manager, isAPModeReachable: isAPModeReachable)
                .navigationSplitViewColumnWidth(min: 190, ideal: 230)
        } detail: {
            NavigationStack {
                VStack(spacing: 12) {
                    if horizontalSizeClass != .regular {
                        deviceSwitcher
                    }

                if mode == .simple {
                    // Simple mode controls (fan & light)
                    ScrollView {
                    VStack(spacing: 20) {
                        // Fan Section
                        if shouldShowFanControls {
                            sectionContainer {
                            HStack {
                                Image(systemName: "fanblades.fill").foregroundStyle(.blue)
                                Text("Fan").font(.headline)
                                Spacer()
                            }

                            HStack {
                                Slider(value: $fanSpeed, in: 0...100, step: 1) { Text("Fan Speed") } onEditingChanged: { editing in
                                    if !editing { sendFanPWM() }
                                }
                                Button("\(Int(fanSpeed))%") {
                                    presentPercentagePrompt(for: .fan)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Set fan speed, \(Int(fanSpeed)) percent")
                                .frame(width: 44, alignment: .trailing)
                            }
                            }
                        }

                        // Light Section
                        sectionContainer {
                            HStack {
                                Image(systemName: "lightbulb.fill").foregroundStyle(.yellow)
                                Text("Light").font(.headline)
                                Spacer()
                                Toggle("", isOn: userLightPower)
                                    .labelsHidden()
                            }

                            HStack {
                                Slider(value: userBrightness, in: 0...100, step: 1) { Text("Brightness") } onEditingChanged: { editing in
                                    isEditingBrightness = editing
                                    if !editing { sendLightState() }
                                }
                                Button("\(Int(brightness))%") {
                                    presentPercentagePrompt(for: .brightness)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Set brightness, \(Int(brightness)) percent")
                                .frame(width: 44, alignment: .trailing)
                                .foregroundStyle(.primary)
                            }
                        }

                        sectionContainer {
                            HStack {
                                Image(systemName: "paintpalette.fill").foregroundStyle(.pink)
                                Text("Color").font(.headline)
                                Spacer()
                                ColorPicker("Choose Color", selection: userColorSelection, supportsOpacity: false)
                                    .labelsHidden()
                                    .accessibilityLabel("Choose color")
                            }

                            ColorWheel(color: userColorSelection) {
                                sendSelectedColor()
                            }
                            .frame(maxWidth: 280)
                            .frame(maxWidth: .infinity)
                        }

                        sectionContainer {
                            HStack {
                                Image(systemName: "star.fill").foregroundStyle(.orange)
                                Text("Presets").font(.headline)
                                Spacer()
                                Button(action: { fetchPresets() }) {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .accessibilityLabel("Refresh Presets")
                            }

                            if presets.isEmpty {
                                Text("No presets available").foregroundStyle(.secondary)
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(presets, id: \._id) { p in
                                            Button(action: { applyPreset(p._id) }) {
                                                Text(p.name)
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 8)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 12)
                                                            .fill((activePresetID == p._id) ? Color.accentColor.opacity(0.35) : Color.accentColor.opacity(0.15))
                                                    )
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 12)
                                                            .stroke((activePresetID == p._id) ? Color.accentColor : Color.clear, lineWidth: 2)
                                                    )
                                                    .foregroundStyle((activePresetID == p._id) ? Color.accentColor : Color.primary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                    .onAppear {
                        fetchPresets()
                        fetchActivePreset()
                    }
                    .frame(maxWidth: 760)
                    .padding()
                    .frame(maxWidth: .infinity)
                    }
                } else {
                    // Web mode: show WebView or placeholder
                    if let device = manager.selectedDevice, let url = URL(string: "http://\(device.ip)") {
                        #if targetEnvironment(macCatalyst)
                        WebView(webView: webViewCache.webView(for: device), url: url)
                            .id(device.id)
                        #else
                        WebView(webView: webViewCache.webView(for: device), url: url)
                            .id(device.id)
                            .ignoresSafeArea()
                        #endif
                    } else {
                        Spacer()
                        Text("No WLED device selected")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .navigationTitle(manager.selectedDevice?.name ?? "WLED Fan & Light")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Mode", selection: $mode) {
                        Text("Simple").tag(Mode.simple)
                        Text("Web").tag(Mode.web)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .fixedSize()
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingSettings = true
                    } label: {
                        Label("Manage Devices", systemImage: "rectangle.connected.to.line.below")
                    }
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .toolbar(.visible, for: .navigationBar)
            .sheet(isPresented: $showingSettings) {
                SettingsView(manager: manager, webViewCache: webViewCache)
            }
            .alert(percentagePromptTitle, isPresented: $isShowingPercentagePrompt) {
                TextField("0–100", text: $percentageInput)
                    .keyboardType(.numberPad)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    applyPercentagePrompt()
                }
                .disabled(!percentageInputIsValid)
            } message: {
                Text("Enter a whole number from 0 to 100.")
            }
            .onAppear {
                if let selectedDevice = manager.selectedDevice {
                    markDeviceUsed(selectedDevice)
                } else {
                    webViewCache.updatePreloadedDevices(manager.devices)
                }
            }
            .onChange(of: manager.selectedDevice) { _, selectedDevice in
                if let selectedDevice {
                    markDeviceUsed(selectedDevice)
                }
                colorDebounceWorkItem?.cancel()
                colorDebounceWorkItem = nil
                isFanAddonEnabled = false
                fetchFanAddonStatus()
                fetchPresets()
                fetchActivePreset()
                fetchBrightness()
            }
            .onAppear {
                startBrightnessPolling()
                fetchFanAddonStatus()
                startAPModeReachabilityPolling()
            }
            .onDisappear {
                stopBrightnessPolling()
                stopAPModeReachabilityPolling()
            }
            }
        }
    }

    private func markDeviceUsed(_ device: WLEDDevice) {
        guard let index = manager.devices.firstIndex(where: { $0.id == device.id }) else {
            webViewCache.updatePreloadedDevices(manager.devices)
            return
        }

        manager.devices[index].lastUsedAt = Date()
        let updatedDevice = manager.devices[index]
        if manager.selectedDevice?.id == device.id {
            manager.selectedDevice = updatedDevice
        }
        webViewCache.updatePreloadedDevices(manager.devices)
    }

    private var deviceSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if isAPModeReachable {
                    deviceChip(name: "AP Mode", ip: "4.3.2.1")
                }

                ForEach(manager.devices.filter { $0.showOnHome != false }) { device in
                    deviceChip(name: device.name, ip: device.ip)
                }
            }
            .padding(.horizontal)
        }
        .padding(.top, 8)
        .accessibilityLabel("Switch device")
    }

    private func deviceChip(name: String, ip: String) -> some View {
        let isSelected = manager.selectedDevice?.ip == ip

        return Button {
            manager.selectedDevice = manager.devices.first(where: { $0.ip == ip })
                ?? WLEDDevice(name: name, ip: ip)
        } label: {
            VStack(spacing: 5) {
                Text(name)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)

                Capsule()
                    .fill(isSelected ? Color.accentColor : Color.clear)
                    .frame(height: 2)
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(isSelected ? "Selected" : "")
    }

    // MARK: - Section styling helper
    @ViewBuilder
    private func sectionContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
    }

    private func setBrightnessFromUser(_ value: Double) {
        brightness = value
        lastLightUserAction = Date()
        isLightUpdating = true
        scheduleDebouncedLightSend()
    }

    private func setLightPowerFromUser(_ isOn: Bool) {
        isLightOn = isOn
        lastLightUserAction = Date()
        isLightUpdating = true
        if isOn && brightness <= 0 {
            brightness = 5
        }
        sendLightState()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            isLightUpdating = false
        }
    }

    private func presentPercentagePrompt(for target: PercentagePromptTarget) {
        percentagePromptTarget = target
        let currentValue = target == .fan ? fanSpeed : brightness
        percentageInput = String(Int(currentValue))
        isShowingPercentagePrompt = true
    }

    private func applyPercentagePrompt() {
        guard percentageInputIsValid, let value = Int(percentageInput) else { return }

        switch percentagePromptTarget {
        case .fan:
            fanSpeed = Double(value)
            sendFanPWM()
        case .brightness:
            setBrightnessFromUser(Double(value))
        }
    }

    // MARK: - Fan via HTTP JSON
    private func sendFanPWM() {
        guard let device = manager.selectedDevice else { return }
        guard let url = URL(string: "http://\(device.ip)/json") else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let jsonData: [String: Any] = [
            "PWM-fan": [
                "speed": Int(fanSpeed),
                "lock": true
            ]
        ]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: jsonData)
        } catch { return }

        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }

    // MARK: - Light via HTTP JSON (persistent)
    private func sendLightState() {
        guard let device = manager.selectedDevice else { return }
        guard let url = URL(string: "http://\(device.ip)/json/state") else { return }

        let scaledBri = max(0, min(255, Int((brightness / 100.0) * 255)))
        let effectiveBri = isLightOn ? max(scaledBri, 5) : 0
        let body: [String: Any] = [
            "on": isLightOn,
            "bri": effectiveBri
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch { return }

        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }

    private func scheduleColorSend() {
        colorDebounceWorkItem?.cancel()
        let minimumInterval: TimeInterval = 0.25
        let elapsed = Date().timeIntervalSince(lastColorSendDate)
        let delay = max(0, minimumInterval - elapsed)
        let work = DispatchWorkItem {
            sendSelectedColor()
        }
        colorDebounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func sendSelectedColor() {
        colorDebounceWorkItem?.cancel()
        colorDebounceWorkItem = nil
        lastColorSendDate = Date()

        guard let device = manager.selectedDevice,
              let url = URL(string: "http://\(device.ip)/json/state") else { return }

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 1
        guard UIColor(selectedColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return }

        let body: [String: Any] = [
            "seg": [[
                "id": 0,
                "fx": 0,
                "col": [[
                    Int((red * 255).rounded()),
                    Int((green * 255).rounded()),
                    Int((blue * 255).rounded())
                ]]
            ]]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        request.httpBody = data
        URLSession.shared.dataTask(with: request).resume()
    }

    private func scheduleDebouncedLightSend() {
        lightDebounceWorkItem?.cancel()
        let work = DispatchWorkItem {
            sendLightState()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                isLightUpdating = false
            }
        }
        lightDebounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func startAPModeReachabilityPolling() {
        apModeReachabilityTimer?.invalidate()
        probeAPModeReachability()
        apModeReachabilityTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            probeAPModeReachability()
        }
    }

    private func stopAPModeReachabilityPolling() {
        apModeReachabilityTimer?.invalidate()
        apModeReachabilityTimer = nil
    }

    private func probeAPModeReachability() {
        guard let url = URL(string: "http://4.3.2.1/json/info") else {
            isAPModeReachable = false
            return
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2)
        request.httpMethod = "GET"
        URLSession.shared.dataTask(with: request) { data, response, error in
            let info = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let isReachable = error == nil
                && (response as? HTTPURLResponse)?.statusCode == 200
                && info?["brand"] as? String == "WLED"

            DispatchQueue.main.async {
                self.isAPModeReachable = isReachable
            }
        }.resume()
    }

    private func fetchFanAddonStatus() {
        guard let device = manager.selectedDevice,
              let url = URL(string: "http://\(device.ip)/json/info") else {
            isFanAddonEnabled = false
            return
        }

        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data,
                  let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                DispatchQueue.main.async {
                    guard self.manager.selectedDevice?.ip == device.ip else { return }
                    self.isFanAddonEnabled = false
                }
                return
            }

            let usermods = response["u"] as? [String: Any]
            let fanInfo = usermods?["PWM-fan"] as? [String]
            let statusMarkup = fanInfo?.first ?? ""
            let addonEnabled = statusMarkup.contains("icons on") && !statusMarkup.contains("icons off")

            DispatchQueue.main.async {
                guard self.manager.selectedDevice?.ip == device.ip else { return }
                self.isFanAddonEnabled = addonEnabled
            }
        }.resume()
    }

    // MARK: - Brightness Polling
    private func startBrightnessPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            let recentUserAction = Date().timeIntervalSince(lastLightUserAction) < 1.0
            guard !isEditingBrightness && !isLightUpdating && !recentUserAction else { return }
            fetchBrightness()
        }
    }

    private func stopBrightnessPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func fetchBrightness() {
        guard let device = manager.selectedDevice, let url = URL(string: "http://\(device.ip)/json/state") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let onFromJSON = (json["on"] as? Bool)
            let bri = json["bri"] as? Int ?? 0
            let sliderValue = max(0, min(100, Int(((Double(bri) / 255.0) * 100.0).rounded())))
            let deviceColor = Self.colorFromWLEDState(json)
            DispatchQueue.main.async {
                if !self.isLightUpdating {
                    let recentUserAction = Date().timeIntervalSince(self.lastLightUserAction) < 1.0
                    if !recentUserAction {
                        self.brightness = Double(sliderValue)
                        if let on = onFromJSON {
                            self.isLightOn = on
                        } else {
                            self.isLightOn = (bri > 0)
                        }
                    }
                }

                let recentColorAction = Date().timeIntervalSince(self.lastColorUserAction) < 1.0
                if !recentColorAction, let deviceColor {
                    self.selectedColor = deviceColor
                }
            }
        }.resume()
    }

    private static func colorFromWLEDState(_ json: [String: Any]) -> Color? {
        guard let segments = json["seg"] as? [[String: Any]],
              let colorGroups = segments.first?["col"] as? [[Int]],
              let rgb = colorGroups.first,
              rgb.count >= 3 else {
            return nil
        }

        return Color(
            red: Double(rgb[0]) / 255,
            green: Double(rgb[1]) / 255,
            blue: Double(rgb[2]) / 255
        )
    }

    struct WLEDPre: Decodable {
        let _id: Int
        let name: String
    }

    private func fetchPresets() {
        guard let device = manager.selectedDevice, let url = URL(string: "http://\(device.ip)/presets.json") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data else { return }
            // presets.json is typically a dictionary of id->object. We'll try to decode into a map then map to array.
            if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                var items: [WLEDPre] = []
                for (key, value) in dict {
                    if let id = Int(key), let obj = value as? [String: Any], let name = obj["n"] as? String {
                        items.append(WLEDPre(_id: id, name: name))
                    }
                }
                let sorted = items.sorted { $0._id < $1._id }
                DispatchQueue.main.async { self.presets = sorted }
            }
        }.resume()
    }
    
    private func fetchActivePreset() {
        guard let device = manager.selectedDevice, let url = URL(string: "http://\(device.ip)/json/state") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data else { return }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let ps = json["ps"] as? Int
                DispatchQueue.main.async { self.activePresetID = ps }
            }
        }.resume()
    }

    private func applyPreset(_ id: Int) {
        self.activePresetID = id
        guard let device = manager.selectedDevice, let url = URL(string: "http://\(device.ip)/json/state") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["ps": id]
        do { request.httpBody = try JSONSerialization.data(withJSONObject: body) } catch { return }
        URLSession.shared.dataTask(with: request) { _, _, _ in
            // Re-fetch to confirm active preset
            fetchActivePreset()
        }.resume()
    }
}

#Preview { ContentView() }

