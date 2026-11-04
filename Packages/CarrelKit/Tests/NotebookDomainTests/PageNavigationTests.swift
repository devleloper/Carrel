import Foundation
import NotebookDomain
import Testing

struct PageNavigationTests {
    private static let notebookJSON = """
        {
          "cover" : { "preset" : "forestCloth" },
          "createdAt" : "2027-01-15T08:00:00Z",
          "defaultPageSize" : { "height" : 841.89, "width" : 595.28 },
          "defaultPaper" : { "style" : "ruledWithMargin", "tone" : "cream" },
          "id" : "6F1C2B3A-1111-4C2B-9C3D-000000000001",
          "isFavorite" : false,
          "modifiedAt" : "2027-01-15T09:00:00Z",
          "sortKey" : "i",
          "tagIDs" : [],
          "title" : "Linear Algebra"
        }
        """

    private func decodeNotebook(adding field: String? = nil) throws -> Notebook {
        let title = #""title" : "Linear Algebra""#
        let json = Self.notebookJSON.replacing(title, with: [title, field].compactMap(\.self).joined(separator: ", "))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Notebook.self, from: Data(json.utf8))
    }

    private func encodedFields(of notebook: Notebook) throws -> [String: Any]? {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(notebook)) as? [String: Any]
    }

    /// The raw values are what notebooks store; renaming a case would change how existing notebooks open.
    @Test func everyModeKeepsItsStoredName() {
        #expect(PageNavigation.allCases.map(\.rawValue) == ["pageTurning", "verticalScroll"])
    }

    @Test func aNotebookFromBeforeTheChoiceKeepsScrollingVertically() throws {
        let notebook = try decodeNotebook()

        #expect(notebook.pageNavigation == .verticalScroll)
        #expect(try encodedFields(of: notebook)?["pageNavigation"] == nil)
    }

    @Test func aNotebookThatTurnsPagesSaysSo() throws {
        let notebook = try decodeNotebook(adding: #""pageNavigation" : "pageTurning""#)

        #expect(notebook.pageNavigation == .pageTurning)
    }

    /// A mode from a newer app opens as vertical scroll here and is written back as it was, so that app still finds
    /// it.
    @Test func aModeFromANewerAppIsReadAsVerticalScrollAndKept() throws {
        let notebook = try decodeNotebook(adding: #""pageNavigation" : "horizontalScroll""#)

        #expect(notebook.pageNavigation == .verticalScroll)
        #expect(try encodedFields(of: notebook)?["pageNavigation"] as? String == "horizontalScroll")
    }

    @Test func choosingAModeStoresIt() throws {
        var notebook = try decodeNotebook()

        notebook.pageNavigation = .pageTurning

        #expect(try encodedFields(of: notebook)?["pageNavigation"] as? String == "pageTurning")
    }
}
