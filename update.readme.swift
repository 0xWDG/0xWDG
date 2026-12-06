#!/usr/bin/env swift

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Decodes the fields used from the profile data service.
private struct ProfileData: Decodable {
    /// The latest and randomly selected blog posts.
    struct Blog: Decodable {
        /// Display title used in the README link.
        let title: String
        /// Destination URL for the blog post.
        let url: String
    }

    /// Featured app details returned by the profile service.
    struct App: Decodable {
        /// App name shown in the featured work section.
        let name: String
        /// App page URL.
        let url: String
        /// App icon URL.
        let icon: String
        /// App description, limited before display.
        let description: String
    }

    /// Featured repository details returned by the profile service.
    struct Project: Decodable {
        /// Repository name shown in the README.
        let name: String
        /// Repository URL.
        let url: String
        /// Repository description.
        let description: String
        /// Repository icon URL.
        let icon: String
    }

    /// Latest blog post.
    let blog: Blog
    /// Randomly selected blog post.
    let randomBlog: Blog
    /// Featured app.
    let app: App
    /// Featured project.
    let project: Project

    private enum CodingKeys: String, CodingKey {
        case blog
        case randomBlog = "random_blog"
        case app
        case project
    }
}

/// Decodes the repository statistics response.
private struct RepositoryStats: Decodable {
    /// Total stars across the user's repositories.
    let stars: Int
    /// Total forks across the user's repositories.
    let forks: Int
}

/// Retrieves a URL and returns its response body after validating the HTTP status.
///
/// - Parameter url: The HTTPS endpoint to request.
/// - Returns: The bytes returned by the server.
/// - Throws: A network error or an error when the server returns a non-success status.
private func fetch(_ url: URL) throws -> Data {
    let semaphore = DispatchSemaphore(value: 0)
    var result: Result<Data, Error>!

    URLSession.shared.dataTask(with: url) { data, response, error in
        defer { semaphore.signal() }

        if let error {
            result = .failure(error)
            return
        }

        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode),
              let data else {
            result = .failure(URLError(.badServerResponse))
            return
        }

        result = .success(data)
    }.resume()

    semaphore.wait()
    return try result.get()
}

/// Replaces a README template token without interpreting replacement characters.
///
/// - Parameters:
///   - token: The literal placeholder to find.
///   - value: The text that should replace each occurrence.
///   - template: The template being updated.
/// - Returns: The template with every occurrence replaced.
private func replacing(_ token: String, with value: String, in template: String) -> String {
    template.replacingOccurrences(of: token, with: value)
}

do {
    let profileURL = URL(string: "https://wesleydegroot.nl/gh-api")!
    let statsURL = URL(string: "https://api.github-star-counter.workers.dev/user/0xWDG")!
    let decoder = JSONDecoder()
    let profile = try decoder.decode(ProfileData.self, from: fetch(profileURL))
    let stats = try decoder.decode(RepositoryStats.self, from: fetch(statsURL))
    let templateURL = URL(fileURLWithPath: "README.template.md")
    var readme = try String(contentsOf: templateURL, encoding: .utf8)

    //
    let blogSocialImage = {
        profile.blog.url
        .replacingOccurrences(of: "/blog/", with: "/assets/socials/")
        .appending(".png")
    }()

    let replacements = [
        // Blog-related replacements
        ("{{BLOGPOST}}", "[\(profile.blog.title)](\(profile.blog.url))"),
        ("{{BLOG_URL}}", profile.blog.url),
        ("{{BLOG_SOCIAL_IMAGE}}", blogSocialImage),
        ("{{BLOG_TITLE}}", profile.blog.title),
        ("{{RND_BLOGPOST}}", "[\(profile.randomBlog.title)](\(profile.randomBlog.url))"),
        ("{{HIGHLIGHTEDAPPLICATION}}", profile.app.name),
        // Application-related replacements
        ("{{APPLICATION_NAME}}", profile.app.name),
        ("{{APPLICATION_URL}}", profile.app.url),
        ("{{APPLICATION_ICON_URL}}", profile.app.icon),
        ("{{APPLICATION_DESCRIPTION}}", String(profile.app.description.prefix(200))),
        // Project-related replacements
        ("{{PROJECT_NAME}}", profile.project.name),
        ("{{PROJECT_URL}}", profile.project.url),
        ("{{PROJECT_DESCRIPTION}}", String(profile.project.description.prefix(200))),
        ("{{PROJECT_ICON_URL}}", profile.project.icon),
        ("{{HIGHLIGHTEDPROJECT}}", "[\(profile.project.name)](\(profile.project.url))"),
        ("{{TOTAL_STARS}}", String(stats.stars)),
        ("{{TOTAL_FORKS}}", String(stats.forks))
    ]

    for (token, value) in replacements {
        readme = replacing(token, with: value, in: readme)
    }

    try readme.write(to: URL(fileURLWithPath: "README.md"), atomically: true, encoding: .utf8)
} catch {
    fputs("Failed to update README: \(error)\n", stderr)
    exit(EXIT_FAILURE)
}
