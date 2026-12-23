import ProjectDescription

// The workspace holds the shipping apps and the feature harnesses. Harnesses are separate
// projects beside their feature's tests, so no shipping target or release can include them.
let workspace = Workspace(
    name: "Airlift",
    projects: [
        ".",
        "../../packages/apple/Playback/Tests/Harnesses/macOS",
        "../../packages/apple/Remote/Tests/Harnesses/iOS",
    ]
)
