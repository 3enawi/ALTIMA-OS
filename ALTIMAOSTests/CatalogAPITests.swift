import XCTest
@testable import ALTIMAOS

final class CatalogAPITests: XCTestCase {
    func testMixedResultsKeepMoviesAndSeriesWithTheSameNumericID() throws {
        let example = """
        {
          "page": 1,
          "total_pages": 2,
          "results": [
            {"media_type":"person","id":3,"name":"Person"},
            {"media_type":"movie","id":8,"title":"Movie","release_date":"2023-01-01","poster_path":"/poster.jpg"},
            {"media_type":"tv","id":8,"name":"Series","first_air_date":"2024-01-01"},
            {"media_type":"movie","id":9,"title":"Adult title","adult":true}
          ]
        }
        """
        let page = try JSONDecoder().decode(CatalogPage.self, from: Data(example.utf8))
        XCTAssertEqual(page.titles.map(\.id), ["movie:8", "tv:8"])
        XCTAssertEqual(page.titles.map(\.year), ["2023", "2024"])
        XCTAssertEqual(page.titles.first?.posterURL?.absoluteString, "https://image.tmdb.org/t/p/w342/poster.jpg")
        XCTAssertEqual(page.totalPages, 2)
    }

    func testFilteredSearchDecodesResultsWithoutMediaType() throws {
        let json = """
        {"page":1,"total_pages":1,"results":[{"id":42,"name":"Series"}]}
        """
        let decoder = JSONDecoder()
        decoder.userInfo[try XCTUnwrap(CatalogMediaKind.fallbackKey)] = CatalogMediaKind.tv
        let page = try decoder.decode(CatalogPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.titles.first?.id, "tv:42")
    }

    func testDetailsDecodeIMDbIdentifierAndSeasonNumber() throws {
        let example = """
        {"external_ids":{"imdb_id":"tt1234567"},"seasons":[{"name":"Season 1","season_number":1}]}
        """
        let details = try JSONDecoder().decode(CatalogDetails.self, from: Data(example.utf8))
        XCTAssertEqual(details.externalIDs?.imdbID, "tt1234567")
        XCTAssertEqual(details.seasons?.first?.number, 1)
    }

    func testOMDbRatingDecodesProviderFieldNames() throws {
        let example = """
        {"Response":"True","imdbRating":"8.1","Ratings":[{"Source":"Internet Movie Database","Value":"8.1/10"}]}
        """
        let result = try JSONDecoder().decode(CatalogRating.self, from: Data(example.utf8))
        XCTAssertEqual(result.imdbRating, "8.1")
        XCTAssertEqual(result.ratings?.first?.value, "8.1/10")
    }
}
