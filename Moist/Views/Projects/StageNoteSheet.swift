//
//  StageNoteSheet.swift
//  Rawdea
//

import SwiftUI

struct StageChange: Identifiable {
    let stage: ProjectStage
    var id: ProjectStage { stage }
}

/// Moves a Project's stage, with a note about the change.
struct StageNoteSheet: View {

    let projectId: UUID
    let stage: ProjectStage
    let onMoved: (Project) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var isMoving = false
    @State private var errorMessage: String?

    private var draft: RawdeaPostDraft { RawdeaPostDraft(content: note) }

    private var canMove: Bool {
        !isMoving && draft.isValid
    }

    var body: some View {

        NavigationStack {

            Form {

                Section {
                    TextField("What changed?", text: $note, axis: .vertical)
                        .lineLimit(3...8)
                    RawdeaCharacterLimitText(
                        count: RawdeaTextLength.count(note),
                        limit: RawdeaPostDraft.characterLimit,
                        threshold: 40
                    )
                } header: {
                    Text("Note")
                } footer: {
                    Text("It's published as your Progress post.")
                }

                if let errorMessage {
                    RawdeaInlineError(message: errorMessage)
                }
            }
            .disabled(isMoving)
            .scrollContentBackground(.hidden)
            .background(RawdeaPalette.canvas)
            .navigationTitle("Move to \(stage.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isMoving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isMoving {
                        ProgressView()
                    } else {
                        Button("Move") {
                            Task { await move() }
                        }
                        .disabled(!canMove)
                    }
                }
            }
            .onChange(of: note) { _, _ in errorMessage = nil }
        }
        .interactiveDismissDisabled(isMoving || !note.isEmpty)
    }

    private func move() async {
        guard canMove else { return }

        isMoving = true
        errorMessage = nil
        defer { isMoving = false }

        do {
            let project = try await ProjectService().setStage(
                projectId: projectId,
                stage: stage,
                note: draft.trimmedContent
            )
            onMoved(project)
            dismiss()
        } catch {
            errorMessage = "\(error)".contains("RAWDEA_FILTER_HELD:")
                ? "This note needs a check first, so the stage didn't change. Remove links or reword it."
                : PublicationErrorMessage.from(error)
        }
    }
}
