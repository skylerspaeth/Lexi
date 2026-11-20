//
//  CompletionToast.swift
//  Lexi
//

import SwiftUI

/// A brief, non-interactive confirmation in the middle of the screen (apply it once, to the app's root view): a dark rounded square with a checkmark that draws itself,
/// and a short message. It dismisses itself, never takes touches, and plays a success haptic.
///
///     .completionToast(isPresented: $didImport, message: AppStrings.importCompleteToast)
extension View {
    func completionToast(isPresented: Binding<Bool>, message: LocalizedStringKey, duration: Duration = .seconds(1.6)) -> some View {
        modifier(CompletionToast(isPresented: isPresented, message: message, duration: duration))
    }
}

private struct CompletionToast: ViewModifier {
    @Binding var isPresented: Bool
    let message: LocalizedStringKey
    let duration: Duration

    func body(content: Content) -> some View {
        content
            .overlay {
                // Full bounds, safe areas included, so it sits in the middle of the screen and not of the content area.
                ZStack {
                    if isPresented {
                        ToastBody(message: message)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
            .animation(.spring(duration: 0.35, bounce: 0.2), value: isPresented)
            .sensoryFeedback(.success, trigger: isPresented) { _, shown in shown }
            .task(id: isPresented) {
                guard isPresented else { return }
                try? await Task.sleep(for: duration)
                isPresented = false
            }
    }
}

private struct ToastBody: View {
    let message: LocalizedStringKey
    @State private var drawn = 0.0

    var body: some View {
        VStack(spacing: 16) {
            Checkmark()
                .trim(from: 0, to: drawn)
                .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                .frame(width: 46, height: 46)

            Text(message)
                .font(.headline)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 28)
        .background(Color(white: 0.16, opacity: 0.94), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
        .accessibilityElement(children: .combine)
        .onAppear {
            withAnimation(.easeOut(duration: 0.4).delay(0.15)) {
                drawn = 1
            }
        }
    }
}

private struct Checkmark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.54))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * 0.84))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.92, y: rect.minY + rect.height * 0.18))
        return path
    }
}
