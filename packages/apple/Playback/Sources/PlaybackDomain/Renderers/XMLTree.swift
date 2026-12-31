import Foundation

/// An XML element and everything inside it, read with namespace prefixes dropped: devices
/// disagree on prefixes (`s:` or `SOAP-ENV:`), not on local names.
struct XMLTree {
    var name: String
    /// The element's own character data, untrimmed.
    var text = ""
    var children: [XMLTree] = []

    /// Parses a whole document; nil when it isn't well-formed XML.
    init?(parsing document: Data) {
        let builder = TreeBuilder()
        let parser = XMLParser(data: document)
        parser.delegate = builder
        guard parser.parse(), let root = builder.root else { return nil }
        self = root
    }

    fileprivate init(name: String) {
        self.name = name
    }

    /// The first child element called `name`.
    func child(_ name: String) -> XMLTree? {
        children.first { $0.name == name }
    }

    /// This element or the first element inside it called `name`, depth first.
    func first(named name: String) -> XMLTree? {
        if self.name == name { return self }
        for child in children {
            if let found = child.first(named: name) { return found }
        }
        return nil
    }

    /// The trimmed text of the child called `name`; nil when there is no such child or it holds
    /// only whitespace, which devices send for values they leave out.
    func text(of name: String) -> String? {
        guard let text = child(name)?.text.trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else { return nil }
        return text
    }
}

private final class TreeBuilder: NSObject, XMLParserDelegate {
    private(set) var root: XMLTree?
    private var open: [XMLTree] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String]
    ) {
        let localName = elementName.split(separator: ":").last.map(String.init) ?? elementName
        open.append(XMLTree(name: localName))
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard !open.isEmpty else { return }
        open[open.count - 1].text += string
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        guard !open.isEmpty else { return }
        open[open.count - 1].text += String(decoding: block, as: UTF8.self)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        let element = open.removeLast()
        if open.isEmpty {
            root = element
        } else {
            open[open.count - 1].children.append(element)
        }
    }
}
