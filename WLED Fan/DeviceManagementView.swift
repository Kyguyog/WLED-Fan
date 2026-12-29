import SwiftUI

struct DeviceManagementView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: WLEDManager
    @ObservedObject var webViewCache: WLEDWebViewCache

    private let deviceID: UUID
    @State private var editedName: String
    @State private var editedIP: String
    @State private var isShowingDeleteConfirmation = false
    @State private var isShowingPreloadWarning = false

    init(manager: WLEDManager, webViewCache: WLEDWebViewCache, device: WLEDDevice) {
        self.manager = manager
        self.webViewCache = webViewCache
        self.deviceID = device.id
        _editedName = State(initialValue: device.name)
        _editedIP = State(initialValue: device.ip)
    }

    private var device: WLEDDevice? {
        manager.devices.first(where: { $0.id == deviceID })
    }

    private var trimmedName: String {
        editedName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedIP: String {
        editedIP.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasDuplicateIP: Bool {
        manager.devices.contains {
            $0.id != deviceID && $0.ip.caseInsensitiveCompare(trimmedIP) == .orderedSame
        }
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !trimmedIP.isEmpty && !hasDuplicateIP
    }

    private var showOnHome: Binding<Bool> {
        Binding(
            get: { device?.showOnHome != false },
            set: { shouldShow in
                guard let index = manager.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                manager.devices[index].showOnHome = shouldShow ? true : false
                updateSelectedDeviceIfNeeded(with: manager.devices[index])
            }
        )
    }

    private var preloadWebUI: Binding<Bool> {
        Binding(
            get: { device?.preloadWebUI == true },
            set: { shouldPreload in
                if !shouldPreload {
                    setPreloadWebUI(false)
                    return
                }

                isShowingPreloadWarning = true
            }
        )
    }

    private var showFanControlsOverride: Binding<Bool> {
        Binding(
            get: { device?.showFanControlsOverride == true },
            set: { shouldShow in
                guard let index = manager.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                manager.devices[index].showFanControlsOverride = shouldShow ? true : nil
                updateSelectedDeviceIfNeeded(with: manager.devices[index])
            }
        )
    }

    var body: some View {
        Form {
            if let device {
                Section(header: Text("Device")) {
                    TextField("Name", text: $editedName)
                    TextField("IP or Hostname", text: $editedIP)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if hasDuplicateIP {
                        Text("Another saved device already uses this address.")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    Button("Save Changes", action: saveChanges)
                        .disabled(!canSave)
                }

                Section(header: Text("Home Screen")) {
                    Toggle("Show on Home", isOn: showOnHome)
                }

                Section(header: Text("Web UI")) {
                    Toggle("Preload Web UI", isOn: preloadWebUI)
                    Text("Keeps this device’s web interface ready for faster switching. The five most recently used enabled devices stay preloaded.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(header: Text("Details")) {
                    LabeledContent("Added", value: device.additionMethod?.displayName ?? "Unknown")
                }

                Section(header: Text("Fan Controls")) {
                    Toggle("Show Fan Controls", isOn: showFanControlsOverride)
                    Text("Turn this on if automatic detection doesn’t find the fan add-on.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button("Use This Device") {
                        manager.selectedDevice = device
                        dismiss()
                    }

                    Button("Delete Device", role: .destructive) {
                        isShowingDeleteConfirmation = true
                    }
                }
            } else {
                Text("This device is no longer saved.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(device?.name ?? "Device")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Preload Web UI?", isPresented: $isShowingPreloadWarning) {
            Button("Cancel", role: .cancel) {}
            Button("Enable") {
                setPreloadWebUI(true)
            }
        } message: {
            Text("Keeping multiple web interfaces loaded can cause lag and use more battery. Only the five most recently used enabled devices will stay preloaded.")
        }
        .confirmationDialog(
            "Delete Device?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Device", role: .destructive, action: deleteDevice)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the device from your saved list.")
        }
    }

    private func setPreloadWebUI(_ shouldPreload: Bool) {
        guard let index = manager.devices.firstIndex(where: { $0.id == deviceID }) else { return }
        manager.devices[index].preloadWebUI = shouldPreload
        if shouldPreload {
            manager.devices[index].lastUsedAt = Date()
        }
        webViewCache.updatePreloadedDevices(manager.devices)
        updateSelectedDeviceIfNeeded(with: manager.devices[index])
    }

    private func saveChanges() {
        guard canSave,
              let index = manager.devices.firstIndex(where: { $0.id == deviceID }) else {
            return
        }

        var updatedDevice = manager.devices[index]
        updatedDevice.name = trimmedName
        updatedDevice.ip = trimmedIP
        manager.devices[index] = updatedDevice
        webViewCache.updatePreloadedDevices(manager.devices)
        updateSelectedDeviceIfNeeded(with: updatedDevice)
    }

    private func updateSelectedDeviceIfNeeded(with device: WLEDDevice) {
        guard manager.selectedDevice?.id == deviceID else { return }
        manager.selectedDevice = device
    }

    private func deleteDevice() {
        manager.devices.removeAll { $0.id == deviceID }
        webViewCache.updatePreloadedDevices(manager.devices)
        if manager.selectedDevice?.id == deviceID {
            manager.selectedDevice = nil
        }
        dismiss()
    }
}
