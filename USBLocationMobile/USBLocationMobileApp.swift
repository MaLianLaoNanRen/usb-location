import MapKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct USBLocationMobileApp: App {
    var body: some Scene {
        WindowGroup { MobileMapView() }
    }
}

private struct LocationChoice: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let point: CLLocationCoordinate2D
    let country: String?

    var devicePoint: CLLocationCoordinate2D {
        country == "CN" ? MainlandMapCoordinates.gpsCoordinate(for: point) : point
    }

    var coordinateLabel: String {
        let coordinate = devicePoint
        return String(
            format: "%.6f, %.6f", locale: Locale(identifier: "en_US_POSIX"),
            coordinate.latitude, coordinate.longitude
        )
    }
}

private struct MobileMapView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller = MobileLocationController()
    @State private var camera: MapCameraPosition = .automatic
    @State private var choice: LocationChoice?
    @State private var resolvingPoint = false
    @State private var geocoding: Task<Void, Never>?
    @State private var showingSearch = false
    @State private var showingImporter = false
    @State private var confirmingRemoval = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                map
                Divider()
                controls
            }
            .navigationTitle("USB 定位")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("导入配对文件", systemImage: "document.badge.plus") {
                            showingImporter = true
                        }
                        if controller.hasPairing {
                            Button("移除配对记录", systemImage: "trash", role: .destructive) {
                                confirmingRemoval = true
                            }
                        }
                    } label: {
                        Label("配对", systemImage: controller.hasPairing ? "iphone" : "iphone.slash")
                    }
                    .disabled(controller.isBusy || controller.activeName != nil)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("搜索地点", systemImage: "magnifyingglass") { showingSearch = true }
                }
            }
            .sheet(isPresented: $showingSearch) {
                PlaceSearchView { result in
                    geocoding?.cancel()
                    resolvingPoint = false
                    choice = result
                    camera = .region(MKCoordinateRegion(
                        center: result.point, latitudinalMeters: 1_400, longitudinalMeters: 1_400
                    ))
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.data]) { result in
                controller.importPairing(result)
            }
            .confirmationDialog("移除这台 iPhone 的本地配对记录？", isPresented: $confirmingRemoval) {
                Button("移除配对记录", role: .destructive) { controller.removePairing() }
            }
        }
        .tint(.teal)
        .onChange(of: scenePhase) {
            if scenePhase == .active { controller.updatePairingStatus() }
        }
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let choice { Marker(choice.name, coordinate: choice.point).tint(.teal) }
            }
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                if let point = proxy.convert(tap.location, from: .local) { pick(point) }
            })
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let choice {
                VStack(alignment: .leading, spacing: 3) {
                    Text(choice.name).font(.headline)
                    if !choice.address.isEmpty {
                        Text(choice.address).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if resolvingPoint {
                        Text("正在确认地图坐标…").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("发送 \(choice.coordinateLabel)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            } else {
                Text("在地图上点选，或搜索地点。").font(.headline)
            }

            if !controller.hasPairing {
                Button("导入这台 iPhone 的配对文件", systemImage: "document.badge.plus") {
                    showingImporter = true
                }
            }
            if let message = controller.message {
                HStack(alignment: .top, spacing: 8) {
                    if controller.isBusy { ProgressView().controlSize(.small) }
                    Text(message)
                        .foregroundStyle(controller.isError ? Color.red : Color.secondary)
                        .textSelection(.enabled)
                }
                .font(.footnote)
            }

            ViewThatFits {
                HStack { restoreButton; setButton }
                VStack { setButton; restoreButton }
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(.regularMaterial)
    }

    private var setButton: some View {
        Button {
            guard let choice else { return }
            Task { await controller.setLocation(name: choice.name, coordinate: choice.devicePoint) }
        } label: {
            Label("设置位置", systemImage: "location.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .disabled(choice == nil || !controller.hasPairing || controller.isBusy || resolvingPoint)
    }

    private var restoreButton: some View {
        Button {
            Task { await controller.restoreLocation() }
        } label: {
            Text("恢复真实定位").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(controller.activeName == nil || controller.isBusy)
    }

    private func pick(_ point: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(point) else { return }
        geocoding?.cancel()
        let pin = LocationChoice(name: "地图选点", address: "", point: point, country: nil)
        choice = pin
        resolvingPoint = true
        geocoding = Task {
            let marker = CLLocation(latitude: point.latitude, longitude: point.longitude)
            let address = try? await CLGeocoder().reverseGeocodeLocation(marker).first
            guard !Task.isCancelled, choice?.id == pin.id else { return }
            choice = LocationChoice(
                name: address?.name ?? pin.name,
                address: address?.locality ?? "",
                point: point, country: address?.isoCountryCode
            )
            resolvingPoint = false
        }
    }
}

private struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [LocationChoice] = []
    @State private var message: String?
    @State private var search: MKLocalSearch?
    let onSelect: (LocationChoice) -> Void

    var body: some View {
        NavigationStack {
            List {
                if search != nil { ProgressView("正在搜索…") }
                if let message { Text(message).foregroundStyle(.secondary) }
                ForEach(results) { result in
                    Button {
                        onSelect(result)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(result.name).foregroundStyle(.primary)
                            Text(result.address.isEmpty ? result.coordinateLabel : result.address)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("搜索地点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("取消") { dismiss() } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "地址或地名")
            .onSubmit(of: .search, submitSearch)
            .onChange(of: query) { cancelSearch() }
            .onDisappear { cancelSearch() }
        }
    }

    private func cancelSearch() {
        search?.cancel()
        search = nil
        results = []
        message = nil
    }

    private func submitSearch() {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        cancelSearch()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        let current = MKLocalSearch(request: request)
        search = current
        Task {
            do {
                let response = try await current.start()
                guard search === current else { return }
                results = response.mapItems.prefix(10).compactMap { item in
                    let point: CLLocationCoordinate2D
                    let address: String
                    let country: String?
                    if #available(iOS 26.0, *) {
                        point = item.location.coordinate
                        address = item.address?.fullAddress ?? ""
                        country = item.addressRepresentations?.region?.identifier
                    } else {
                        point = item.placemark.coordinate
                        address = item.placemark.title ?? ""
                        country = item.placemark.countryCode
                    }
                    guard CLLocationCoordinate2DIsValid(point) else { return nil }
                    return LocationChoice(name: item.name ?? term, address: address, point: point, country: country)
                }
                if results.isEmpty { message = "没有找到地点。请试试补全城市或街道。" }
            } catch {
                guard search === current else { return }
                message = "搜索失败。请检查网络后重试。"
            }
            search = nil
        }
    }
}
