//
//  PostIt.swift
//  Punty
//
//  Created by Lorenzo Cerato on 14/08/25.
//

import Foundation
import SwiftUI
import MarkdownUI

struct PostIt: View {
    /* 0..360 */
    var hue: Double = 314
    @ObservedObject var note: Note
    
    // Check if this is the welcome note
    private var isWelcomeNote: Bool {
        return note.id?.uuidString == "00000000-0000-0000-0000-000000000001"
    }
    
    private var isPendingNote: Bool {
        return note.isPending
    }

    private var categoryName: String {
        if isWelcomeNote {
            return "Tutorial"
        }
        if isPendingNote {
            return "In Sospeso"
        }
        return note.category?.name ?? "Senza Categoria"
    }
    
    // Use the display hue (virtual purple/blue for welcome note)
    private var displayHue: Double {
        if isWelcomeNote {
            return 250.0 // Purple/blue color for tutorial
        }
        if isPendingNote {
            return 30.0 // Orange/yellow hue (around 30-50 for standard orange)
        }
        return hue
    }

    private var titleText: String {
        if isPendingNote {
            return "Nuovi appunti"
        }
        return (note.title?.isEmpty == false) ? note.title! : "Nuova nota"
    }

    private var contentPreview: String {
        if isPendingNote {
            return "Audio disponibile. Tocca per continuare la registrazione o completare l'analisi."
        }
        let raw = note.content ?? ""
        return removeMarkers(stripMarkdown(from: raw))
    }

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .pillowMaterial(shadow: false)
            
            VStack {
                Spacer(minLength: 30)
            
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.Radius.small - 8)
                        .postItMaterial(hue: displayHue / 360)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                        .padding(.top, 4)
                    
                    //Post it content
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            //Category
                            Text(categoryName.uppercased())
                                .font(.custom("Patrick Hand", size: 15))
                                .foregroundStyle(Color(hue: displayHue / 360,
                                                       saturation: Theme.Saturation.primary,
                                                       brightness: Theme.Brightness.primary))
                            
                            // Title
                            Text(titleText)
                                .fontWeight(.semibold)
                                .foregroundStyle(.black)
                                .font(.system(size: 15))
                                .lineLimit(2)

                            // Content
                            Text(contentPreview)
                                .font(.system(size: 8))
                                .opacity(0.7)
                                .foregroundStyle(Color(hue: displayHue / 360,
                                                       saturation: Theme.Saturation.primary,
                                                       brightness: Theme.Brightness.primary))
                                .fontWeight(.light)
                                .lineLimit(5)
                            
                            Spacer(minLength: 0)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .padding(10)
                    .padding(.horizontal, 6)
                }
            }
        }
        .aspectRatio(0.9, contentMode: .fit)
    }
    
    //Same function as the one in NoteView but with edge cases for non-closing markers (since the content is truncated)
    private func removeMarkers(_ content: String) -> String {
        var result = content
        do {
            // Case 1: well-formed [[aN]]...[[/aN]]
            let regexFull = try NSRegularExpression(
                pattern: #"\[\[a\d+\]\](.*?)\[\[/a\d+\]\]"#,
                options: [.dotMatchesLineSeparators]
            )
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regexFull.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: "$1"
            )
            
            // Case 2: dangling opening [[aN]] (without closing)
            let regexOpen = try NSRegularExpression(pattern: #"\[\[a\d+\]\]"#)
            result = regexOpen.stringByReplacingMatches(
                in: result,
                options: [],
                range: NSRange(result.startIndex..<result.endIndex, in: result),
                withTemplate: ""
            )
            
            // Case 3: dangling closing [[/aN]] (without opening)
            let regexClose = try NSRegularExpression(pattern: #"\[\[/a\d+\]\]"#)
            result = regexClose.stringByReplacingMatches(
                in: result,
                options: [],
                range: NSRange(result.startIndex..<result.endIndex, in: result),
                withTemplate: ""
            )
            
        } catch {
            print("Regex error in removeMarkers:", error)
        }
        return result
    }

    
    private func stripMarkdown(from text: String) -> String {
        var result = text
        
        // Remove the first title line (# Title)
        result = result.replacingOccurrences(of: "(?m)^#\\s.*\\n?", with: "", options: .regularExpression)
        
        // Remove the first subtitle line (## Subtitle or ### Subtitle)
        result = result.replacingOccurrences(of: "(?m)^##+\\s.*\\n?", with: "", options: .regularExpression)
        
        // --- Now strip remaining markdown ---
        
        // Remove code blocks ```
        result = result.replacingOccurrences(of: "```[\\s\\S]*?```", with: "", options: .regularExpression)
        
        // Remove inline code `code`
        result = result.replacingOccurrences(of: "`([^`]*)`", with: "$1", options: .regularExpression)
        
        // Remove bold and italic markers
        result = result.replacingOccurrences(of: "\\*\\*([^*]+)\\*\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\*([^*]+)\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "_([^_]+)_", with: "$1", options: .regularExpression)
        
        // Remove strikethrough ~~text~~
        result = result.replacingOccurrences(of: "~~([^~]+)~~", with: "$1", options: .regularExpression)
        
        // Remove blockquotes > quote
        result = result.replacingOccurrences(of: "(?m)^>\\s?", with: "", options: .regularExpression)
        
        // Remove lists - item / * item / 1. item
        result = result.replacingOccurrences(of: "(?m)^\\s*[-*+]\\s+", with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?m)^\\s*\\d+\\.\\s+", with: "", options: .regularExpression)
        
        // Remove links [text](url)
        result = result.replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^\\)]+\\)", with: "$1", options: .regularExpression)
        
        // Remove images ![alt](url)
        result = result.replacingOccurrences(of: "!\\[([^\\]]*)\\]\\([^\\)]+\\)", with: "$1", options: .regularExpression)
        
        // Remove horizontal rules (--- or ***)
        result = result.replacingOccurrences(of: "(?m)^[-*_]{3,}$", with: "", options: .regularExpression)
        
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
