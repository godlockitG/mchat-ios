import SwiftUI
import UIKit

/// Встроенный календарь (паритет с CalendarScreen.kt 3.2): сетка месяца,
/// навигация/«Сегодня»/ICS, события дня и ближайшие 30 дней, создание/изменение/удаление
/// своих событий, дни рождения контактов.
struct CalendarContent: View {
    @EnvironmentObject private var app: AppState

    @State private var month = currentMonthString()
    @State private var selectedDate = todayIsoString()
    @State private var data: CalendarData?
    @State private var loading = true
    @State private var error: String?
    @State private var msg: String?

    @State private var eventTitle = ""
    @State private var eventDate = todayIsoString()
    @State private var eventTime = ""
    @State private var eventYearly = false
    @State private var eventPrivate = false
    @State private var eventDesc = ""
    @State private var editingEventId: Int?
    @State private var busy = false
    @State private var exporting = false
    @State private var icsURL: URL?

    private let weekdays = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    private var events: [CalendarItem] { data?.events ?? [] }
    private var dayEvents: [CalendarItem] { events.filter { $0.date == selectedDate } }

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                GhostButton(title: "‹") { changeMonth(-1) }
                GhostButton(title: "Сегодня") { goToday() }
                GhostButton(title: "›") { changeMonth(1) }
                Spacer(minLength: 4)
                GhostButton(title: exporting ? "…" : "ICS", enabled: !exporting) { exportIcs() }
            }
            Text(monthTitle(data?.month ?? month))
                .font(appFont(app.appearance.font, size: 16, weight: .bold))
                .foregroundColor(p.fg)

            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { w in
                    Text(w)
                        .font(appFont(app.appearance.font, size: 11, weight: .semibold))
                        .foregroundColor(p.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            let cells = calendarGridCells(month: data?.month ?? month)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(cells.indices, id: \.self) { idx in
                    if let iso = cells[idx] {
                        dayCell(iso, p)
                    } else {
                        Color.clear.frame(height: 36)
                    }
                }
            }

            if loading && data == nil {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.8).tint(p.accent)
                    Text("Загрузка…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
                }
            } else if let error = error, data == nil {
                Text(error).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
                GhostButton(title: "Повторить") { Task { await load(month) } }
            }

            Text("События дня · \(fmtDateRu(selectedDate))")
                .font(appFont(app.appearance.font, size: 12, weight: .semibold))
                .foregroundColor(p.muted)
            if dayEvents.isEmpty {
                Text("Пока ничего нет").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
            } else {
                ForEach(dayEvents) { item in
                    calendarRow(item, showDate: false, p)
                }
            }

            Text("БЛИЖАЙШИЕ 30 ДНЕЙ")
                .font(appFont(app.appearance.font, size: 11, weight: .bold))
                .foregroundColor(p.muted)
            if let up = data?.upcoming, !up.isEmpty {
                ForEach(up) { item in
                    calendarRow(item, showDate: true, p)
                }
            } else {
                Text("Нет событий в ближайшие 30 дней").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
            }

            if let msg = msg, !msg.isEmpty {
                Text(msg)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(msg.hasPrefix("Ошибка") ? p.danger : p.ok)
            }

            Rectangle().fill(p.line).frame(height: 1)

            Text(editingEventId == nil ? "Новое событие" : "Изменить событие")
                .font(appFont(app.appearance.font, size: 13, weight: .semibold))
                .foregroundColor(p.fg)
            LabeledField(label: "Название", text: $eventTitle, placeholder: "Например, встреча")
            HStack(alignment: .bottom, spacing: 8) {
                LabeledField(label: "Дата (ГГГГ-ММ-ДД)", text: $eventDate, placeholder: "2026-12-31",
                             keyboard: .numbersAndPunctuation, capitalization: .never, disableAutocorrection: true)
                LabeledField(label: "Время (ЧЧ:ММ)", text: $eventTime, placeholder: "необязательно",
                             keyboard: .numbersAndPunctuation, capitalization: .never, disableAutocorrection: true)
            }
            LabeledField(label: "Описание", text: $eventDesc, placeholder: "Детали (необязательно)", multiline: true)
            Toggle(isOn: $eventYearly) {
                Text("Каждый год").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.fg)
            }
            .tint(p.accent)
            Toggle(isOn: $eventPrivate) {
                Text("Только для меня").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.fg)
            }
            .tint(p.accent)
            HStack(spacing: 8) {
                GhostButton(title: "Новое") { resetForm() }
                if editingEventId != nil {
                    GhostButton(title: "Удалить", danger: true, enabled: !busy) { deleteEvent() }
                }
                Spacer(minLength: 0)
                GradientButton(title: editingEventId == nil ? "Создать" : "Сохранить",
                               enabled: !busy, loading: busy) { saveEvent() }
                    .frame(maxWidth: 160)
            }
        }
        .task { await load(month) }
        .sheet(isPresented: Binding(
            get: { icsURL != nil },
            set: { if !$0 { icsURL = nil } }
        )) {
            if let url = icsURL {
                ShareSheet(items: [url]).ignoresSafeArea()
            }
        }
    }

    private func dayCell(_ iso: String, _ p: Palette) -> some View {
        let day = Int(iso.suffix(2)) ?? 0
        let selected = iso == selectedDate
        let isToday = iso == (data?.today ?? todayIsoString())
        let hasEvents = events.contains { $0.date == iso }
        return Button {
            selectedDate = iso
            eventDate = iso
            msg = nil
        } label: {
            VStack(spacing: 1) {
                Text("\(day)")
                    .font(.system(size: 13, weight: selected || isToday ? .bold : .regular))
                    .foregroundColor(selected ? p.onAccent : (isToday ? p.accent : p.fg))
                Circle()
                    .fill(hasEvents ? (selected ? p.onAccent : p.accent) : Color.clear)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? p.accent : (isToday ? p.accent.opacity(0.12) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(day) \(monthTitle(month))"))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func calendarRow(_ item: CalendarItem, showDate: Bool, _ p: Palette) -> some View {
        Button {
            tapItem(item)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                let prefix = item.isBirthday ? "🎂 " : (item.time.isEmpty ? "" : "\(item.time) ")
                Text(prefix + item.title)
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.fg)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                let sub = subText(item, showDate: showDate)
                if !sub.isEmpty {
                    Text(sub)
                        .font(appFont(app.appearance.font, size: 11))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func subText(_ item: CalendarItem, showDate: Bool) -> String {
        var parts: [String] = []
        if showDate { parts.append(fmtDateRu(item.date)) }
        if !item.ownerName.isEmpty { parts.append(item.ownerName) }
        if item.yearly { parts.append("каждый год") }
        if item.visibility == "private" { parts.append("личное") }
        return parts.joined(separator: " · ")
    }

    // MARK: - Действия

    private func tapItem(_ item: CalendarItem) {
        msg = nil
        if item.isBirthday {
            app.openProfile(item.ownerId)
            return
        }
        guard item.editable, let id = item.eventId else {
            msg = "Ошибка: можно менять только свои события"
            return
        }
        editingEventId = id
        eventTitle = item.title
        eventDate = item.date
        eventTime = item.time
        eventYearly = item.yearly
        eventPrivate = item.visibility == "private"
        eventDesc = item.description
        selectedDate = item.date
    }

    private func resetForm() {
        editingEventId = nil
        eventTitle = ""
        eventTime = ""
        eventYearly = false
        eventPrivate = false
        eventDesc = ""
        eventDate = selectedDate
    }

    private func changeMonth(_ delta: Int) {
        month = shiftMonth(month, by: delta)
        msg = nil
        Task { await load(month) }
    }

    private func goToday() {
        let today = todayIsoString()
        month = currentMonthString()
        selectedDate = today
        eventDate = today
        msg = nil
        Task { await load(month) }
    }

    @MainActor
    private func load(_ m: String) async {
        loading = true
        error = nil
        do {
            let cal = try await app.api.calendar(month: m)
            data = cal
            if !cal.month.isEmpty { month = String(cal.month.prefix(7)) }
            if let today = Optional(cal.today), !today.isEmpty, cal.month == currentMonthString() {
                // оставляем выбранную дату; сегодняшнюю подсветим в сетке
            }
        } catch let e as APIError {
            if e.status != 401 { error = e.message }
        } catch {
            self.error = userMessage(error)
        }
        loading = false
    }

    private func saveEvent() {
        guard !busy else { return }
        let title = capitalizeMessageStart(eventTitle.trimmingCharacters(in: .whitespacesAndNewlines))
        let date = eventDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let time = eventTime.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty {
            msg = "Ошибка: нужно название события"
            return
        }
        guard validIsoDate(date) else {
            msg = "Ошибка: дата в формате ГГГГ-ММ-ДД"
            return
        }
        if !time.isEmpty && parseHm(time) == nil {
            msg = "Ошибка: время в формате ЧЧ:ММ"
            return
        }
        busy = true
        msg = nil
        let visibility = eventPrivate ? "private" : "contacts"
        let desc = eventDesc.trimmingCharacters(in: .whitespacesAndNewlines)
        let yearly = eventYearly
        let editing = editingEventId
        Task {
            do {
                let cal = try await app.api.saveCalendarEvent(
                    eventId: editing, title: title, date: date, time: time,
                    yearly: yearly, visibility: visibility, description: desc
                )
                data = cal
                if !cal.month.isEmpty { month = String(cal.month.prefix(7)) }
                selectedDate = date
                msg = editing == nil ? "Событие создано" : "Сохранено"
                editingEventId = nil
                eventTitle = ""
                eventTime = ""
                eventDesc = ""
                eventYearly = false
                eventPrivate = false
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
            busy = false
        }
    }

    private func deleteEvent() {
        guard !busy, let id = editingEventId else { return }
        busy = true
        msg = nil
        Task {
            do {
                let cal = try await app.api.deleteCalendarEvent(eventId: id)
                if let cal = cal {
                    data = cal
                    if !cal.month.isEmpty { month = String(cal.month.prefix(7)) }
                }
                resetForm()
                msg = "Событие удалено"
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
            busy = false
        }
    }

    private func exportIcs() {
        guard !exporting else { return }
        exporting = true
        msg = nil
        Task {
            do {
                let data = try await app.api.downloadIcs()
                let url = MediaImport.tempDir("mchat-ics").appendingPathComponent("now28-calendar.ics")
                try data.write(to: url, options: .atomic)
                icsURL = url
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
            exporting = false
        }
    }

    private func validIsoDate(_ s: String) -> Bool {
        let parts = s.split(separator: "-").map(String.init)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (2000...2100).contains(y), (1...12).contains(m), (1...31).contains(d) else { return false }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        let cal = Calendar(identifier: .gregorian)
        guard let date = cal.date(from: comps) else { return false }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        return back.year == y && back.month == m && back.day == d
    }
}
