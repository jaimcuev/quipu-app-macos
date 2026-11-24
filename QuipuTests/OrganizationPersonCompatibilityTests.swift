import Foundation
import Testing
@testable import Quipu

struct OrganizationPersonCompatibilityTests {
    @Test func existingProfilesDecodeWithoutEmailOrProjects() throws {
        let personID = UUID()
        let json = """
        {"id":"\(personID.uuidString)","name":"Ana","role":"Director","department":"IT","linkedinURL":"","notes":"","customValues":[]}
        """
        let person = try JSONDecoder().decode(OrganizationPerson.self, from: Data(json.utf8))
        #expect(person.id == personID)
        #expect(person.email == nil)
        #expect(person.projectIDs == nil)
        let restored = try JSONDecoder().decode(OrganizationPerson.self, from: JSONEncoder().encode(person))
        #expect(restored == person)
    }
}
