@testable import LeikdagurCore
import Foundation
import Testing

@MainActor
@Suite("FixturesViewModel")
struct FixturesViewModelTests {
    /// A view model that has completed one successful load of `SampleData`.
    private func loadedModel(
        favorites: Set<String> = [],
        countriesError: APIError? = nil
    ) async -> (FixturesViewModel, MockFootballService) {
        let service = MockFootballService()
        service.fixturesToReturn = SampleData.matches
        service.countriesToReturn = SampleData.countries
        service.countriesError = countriesError
        let viewModel = FixturesViewModel(service: service, favoriteCountryNames: favorites)
        await viewModel.load()
        return (viewModel, service)
    }

    @Test func loadPopulatesMatchesAndCountries() async {
        let (viewModel, _) = await loadedModel()
        #expect(viewModel.state == .loaded)
        #expect(viewModel.allMatches.count == 6)
        // Busiest country first, then alphabetical.
        #expect(viewModel.availableCountries.map(\.name) == ["England", "Spain", "Iceland"])
    }

    @Test func countriesAreEnrichedWithISOCodes() async {
        let (viewModel, _) = await loadedModel()
        #expect(viewModel.availableCountries.first { $0.name == "England" }?.code == "GB")
        #expect(viewModel.availableCountries.first { $0.name == "Iceland" }?.code == "IS")
    }

    @Test func selectsBusiestCountryWhenNoDefault() async {
        let (viewModel, _) = await loadedModel()
        #expect(viewModel.selectedCountry?.name == "England")
    }

    @Test func selectsTheFavoriteThatHasFixtures() async {
        let (viewModel, _) = await loadedModel(favorites: ["Iceland"])
        #expect(viewModel.selectedCountry?.name == "Iceland")
    }

    @Test func selectsBusiestFavoriteWhenSeveral() async {
        let (viewModel, _) = await loadedModel(favorites: ["Iceland", "Spain"])
        #expect(viewModel.selectedCountry?.name == "Spain")   // Spain(2) busier than Iceland(1)
    }

    @Test func fallsBackToBusiestWhenNoFavoriteHasFixtures() async {
        let (viewModel, _) = await loadedModel(favorites: ["France"])   // France: no fixtures today
        #expect(viewModel.selectedCountry?.name == "England")           // busiest fallback
        #expect(viewModel.favoriteCountryMatches(limit: 16).isEmpty)
    }

    @Test func leagueSectionsGroupAndOrderByEarliestKickoff() async {
        let (viewModel, _) = await loadedModel()   // England selected (busiest)
        let sections = viewModel.leagueSections
        #expect(sections.count == 2)
        #expect(sections.first?.league.name == "Premier League")
        #expect(sections.first?.matches.map(\.id) == [1, 2])
        #expect(sections.last?.league.name == "Championship")
    }

    @Test func sameLeagueIdDifferentRoundsStayDistinctSections() async throws {
        // Regression: World Cup group-stage fixtures share one league id but have
        // different rounds. They must become distinct sections with unique ids, or
        // SwiftUI's ForEach collapses them and renders one match repeatedly.
        let service = MockFootballService()
        service.countriesToReturn = [Country(name: "World", code: nil)]
        service.fixturesToReturn = [
            makeMatch(id: 1, leagueId: 1, leagueName: "World Cup", country: "World", round: "Group A - 1", kickoff: 100),
            makeMatch(id: 2, leagueId: 1, leagueName: "World Cup", country: "World", round: "Group B - 1", kickoff: 200),
            makeMatch(id: 3, leagueId: 1, leagueName: "World Cup", country: "World", round: "Group C - 1", kickoff: 300),
        ]
        let viewModel = FixturesViewModel(service: service)
        await viewModel.load()
        let sections = viewModel.leagueSections
        #expect(sections.count == 3)
        #expect(Set(sections.map(\.id)).count == 3)                       // ids unique — no collision
        #expect(sections.flatMap(\.matches).map(\.id).sorted() == [1, 2, 3]) // every match rendered once
    }

    @Test func sameLeagueIdAndRoundMergeIntoOneSection() async throws {
        let service = MockFootballService()
        service.countriesToReturn = [Country(name: "World", code: nil)]
        service.fixturesToReturn = [
            makeMatch(id: 1, leagueId: 1, leagueName: "World Cup", country: "World", round: "Group Stage - 1", kickoff: 100),
            makeMatch(id: 2, leagueId: 1, leagueName: "World Cup", country: "World", round: "Group Stage - 1", kickoff: 200),
        ]
        let viewModel = FixturesViewModel(service: service)
        await viewModel.load()
        let sections = viewModel.leagueSections
        #expect(sections.count == 1)
        #expect(sections.first?.matches.count == 2)
    }

    @Test func matchCountIsPerCountry() async throws {
        let (viewModel, _) = await loadedModel()
        let england = try #require(viewModel.availableCountries.first { $0.name == "England" })
        #expect(viewModel.matchCount(for: england) == 3)
    }

    @Test func switchingCountryMakesNoNewRequest() async {
        let (viewModel, service) = await loadedModel()
        #expect(service.fixturesCallCount == 1)
        viewModel.selectedCountry = viewModel.availableCountries.first { $0.name == "Spain" }
        _ = viewModel.matchesForSelectedCountry
        _ = viewModel.leagueSections
        #expect(service.fixturesCallCount == 1)   // unchanged — derived locally
    }

    @Test func searchFiltersCountriesByName() async {
        let (viewModel, _) = await loadedModel()
        viewModel.searchText = "spa"
        #expect(viewModel.filteredCountries.map(\.name) == ["Spain"])
    }

    @Test func favoritesArePinnedToTopBusiestFirst() async {
        let (viewModel, _) = await loadedModel(favorites: ["Iceland", "Spain"])
        // Favorites first (Spain busier than Iceland), then the rest.
        #expect(viewModel.filteredCountries.map(\.name) == ["Spain", "Iceland", "England"])
    }

    @Test func countryDirectoryIsFetchedAtMostOncePerSession() async {
        let (viewModel, service) = await loadedModel()
        // A real second fetch (force past the per-day cache) still reuses the
        // session's country directory.
        await viewModel.load(forceRefresh: true)
        #expect(service.fixturesCallCount == 2)
        #expect(service.countriesCallCount == 1)
    }

    @Test func friendliesAreHiddenByDefaultButKeptInTheRawData() async {
        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        service.fixturesToReturn = SampleData.matches + [
            makeMatch(id: 99, leagueId: 10, leagueName: "Club Friendlies", country: "World"),
        ]
        let viewModel = FixturesViewModel(service: service)   // hideFriendlies defaults true
        await viewModel.load()

        // "World" (friendly-only) is filtered out of every derived list…
        #expect(viewModel.availableCountries.map(\.name) == ["England", "Spain", "Iceland"])
        let world = Country(name: "World", code: nil)
        #expect(viewModel.matchCount(for: world) == 0)
        // …but the raw fixtures (and cache) retain it for a possible un-hide.
        #expect(viewModel.allMatches.count == 7)
    }

    @Test func showingFriendliesRevealsThemWithoutRefetch() async {
        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        service.fixturesToReturn = SampleData.matches + [
            makeMatch(id: 99, leagueId: 10, leagueName: "Club Friendlies", country: "World"),
        ]
        let viewModel = FixturesViewModel(service: service)
        await viewModel.load()
        #expect(service.fixturesCallCount == 1)

        viewModel.hideFriendlies = false
        viewModel.applyFilters()
        #expect(viewModel.availableCountries.contains { $0.name == "World" })
        #expect(service.fixturesCallCount == 1)   // re-projected from cache, no fetch
    }

    @Test func favoriteThatOnlyHasFriendliesShowsNothingWhenHidden() async {
        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        service.fixturesToReturn = SampleData.matches + [
            makeMatch(id: 99, leagueId: 10, leagueName: "Friendlies", country: "World"),
        ]
        let viewModel = FixturesViewModel(service: service, favoriteCountryNames: ["World"])
        await viewModel.load()
        #expect(viewModel.favoriteCountryMatches(limit: 16).isEmpty)
    }

    @Test func failureSurfacesMessageAndClearsData() async {
        let service = MockFootballService()
        service.fixturesError = .rateLimited(message: "slow down")
        let viewModel = FixturesViewModel(service: service)
        await viewModel.load()
        guard case .failed(let message) = viewModel.state else {
            Issue.record("expected .failed, got \(viewModel.state)")
            return
        }
        #expect(message == "slow down")
        #expect(viewModel.allMatches.isEmpty)
        #expect(viewModel.availableCountries.isEmpty)
    }

    @Test func degradesGracefullyWhenCountryDirectoryFails() async {
        let (viewModel, _) = await loadedModel(countriesError: .transport("offline"))
        #expect(viewModel.state == .loaded)
        #expect(viewModel.allMatches.count == 6)
        #expect(viewModel.availableCountries.first?.code == nil)   // flags fall back, fixtures still load
    }

    @Test func applyFavoritesIsIgnoredUntilLoaded() async {
        let viewModel = FixturesViewModel(service: MockFootballService())
        viewModel.favoriteCountryNames = ["Iceland"]
        viewModel.applyFavorites()
        #expect(viewModel.selectedCountry == nil)   // state still idle
    }

    @Test func favoriteCountryMatchesGroupsAcrossFavorites() async {
        let (viewModel, _) = await loadedModel(favorites: ["England", "Iceland"])
        let sections = viewModel.favoriteCountryMatches(limit: 16)
        #expect(sections.map(\.country.name) == ["England", "Iceland"])   // busiest first
        #expect(sections.first?.matches.count == 3)
        #expect(sections.last?.matches.count == 1)
    }

    @Test func favoriteCountryMatchesRespectsLimit() async {
        let (viewModel, _) = await loadedModel(favorites: ["England", "Spain", "Iceland"])
        let sections = viewModel.favoriteCountryMatches(limit: 4)
        #expect(sections.reduce(0) { $0 + $1.matches.count } == 4)   // capped
        #expect(sections.map(\.country.name) == ["England", "Spain"]) // Iceland excluded by cap
        #expect(sections.last?.matches.count == 1)                    // Spain truncated to fit
    }

    @Test func favoriteCountryMatchesSkipsFavoritesWithoutFixtures() async {
        let (viewModel, _) = await loadedModel(favorites: ["France", "Iceland"])
        #expect(viewModel.favoriteCountryMatches(limit: 16).map(\.country.name) == ["Iceland"])
    }

    @Test func loadDetailDelegatesToService() async throws {
        let service = MockFootballService()
        service.detailToReturn = MatchDetail(statistics: [TeamMatchStats(id: 1, teamName: "X", items: [])])
        let viewModel = FixturesViewModel(service: service)
        let detail = try await viewModel.loadDetail(id: 99)
        #expect(detail.statistics.count == 1)
        #expect(service.fixtureDetailCallCount == 1)
    }

    @Test func loadDetailCachesByFixtureId() async throws {
        let service = MockFootballService()
        service.detailToReturn = MatchDetail(statistics: [TeamMatchStats(id: 1, teamName: "X", items: [])])
        let viewModel = FixturesViewModel(service: service)
        _ = try await viewModel.loadDetail(id: 7)
        _ = try await viewModel.loadDetail(id: 7)   // re-open same match
        #expect(service.fixtureDetailCallCount == 1) // second open served from cache
    }

    @Test func loadDetailRethrowsServiceError() async {
        let service = MockFootballService()
        service.detailError = .rateLimited(message: "slow down")
        let viewModel = FixturesViewModel(service: service)
        var thrown: APIError?
        do { _ = try await viewModel.loadDetail(id: 1) } catch let error as APIError { thrown = error } catch {}
        #expect(thrown?.caseName == "rateLimited")
    }
}
