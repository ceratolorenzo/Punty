//
//  MockPostIt.swift
//  Punty
//
//  Mock PostIt data structure and view for landing screen
//

import Foundation
import SwiftUI

// Mock data structure for PostIt content
struct MockPostItData {
    let title: String
    let categoryName: String
    let hue: Double // 0..360
    let content: String
}

// Sample mock data array
let mockPostItData: [MockPostItData] = [
    MockPostItData(
        title: "Derivate fondamentali",
        categoryName: "Matematica",
        hue: 220,
        content: "Definizione: derivata come limite del rapporto incrementale. Regole principali: (x^n)' = n·x^(n-1), (sinx)' = cosx, (cosx)' = -sinx. Importante: derivata misura la velocità di variazione di una funzione."
    ),
    MockPostItData(
        title: "Fotosintesi Clorofilliana",
        categoryName: "Biologia",
        hue: 130,
        content: "Un processo in cui le piante usano luce solare + CO2 + H2O → glucosio + O2. Due fasi: luminosa (nei tilacoidi, produzione di ATP e NADPH) e ciclo di Calvin (stroma, fissazione CO2)."
    ),
    MockPostItData(
        title: "儒家思想 和宗教",
        categoryName: "Cinese",
        hue: 340,
        content: "核心理念：仁 (benevolenza), 礼 (rito), 義 (giustizia). 孔子强调社会秩序和家庭伦理。影响深远：教育、政治、文化。儒教是最古老、历史最丰富的宗教之"
    ),
    MockPostItData(
        title: "Teorema di Pitagora",
        categoryName: "Matematica",
        hue: 220,
        content: "In un triangolo rettangolo: a² + b² = c² (c = ipotenusa). Applicazioni: distanza tra punti nel piano cartesiano. Nota: generalizzabile anche ad altri spazi (teorema di Pitagora in n dimensioni)."
    ),
    MockPostItData(
        title: "La Rivoluzione Francese",
        categoryName: "Storia",
        hue: 20,
        content: "1789: Presa della Bastiglia → inizio rivoluzione. Cause: crisi economica, privilegi nobiltà/clero, idee illuministe. Conseguenze: caduta monarchia assoluta, nascita diritti civili e Dichiarazione dei diritti dell’uomo."
    ),
    MockPostItData(
        title: "La Divina Commedia",
        categoryName: "Italiano",
        hue: 0,
        content: "Opera di Dante Alighieri. Struttura: 3 cantiche (Inferno, Purgatorio, Paradiso), 33 canti ciascuna (più 1 introduttivo). Stile: allegoria viaggio ultraterreno → percorso spirituale uomo."
    ),
    MockPostItData(
        title: "Fenomeno della Diffrazione",
        categoryName: "Fisica",
        hue: 220,
        content: "Quando un’onda incontra un ostacolo/apertura di dimensioni simili alla sua lunghezza d’onda → deviazione e interferenza. Esperimento classico: fenditura singola/doppia → frange luminose."
    ),
    MockPostItData(
        title: "Keynesian Economics",
        categoryName: "Economics",
        hue: 300,
        content: "Keynes argued that during recessions, governments should increase public spending to boost demand. Contrast with classical economics → laissez-faire. Core idea: demand drives production and employment."
    ),
    MockPostItData(
        title: "Idee - Progetto Startup",
        categoryName: "Business",
        hue: 280,
        content: "Un'applicazione che permette agli studenti di creare appunti registrando le lezioni. Si chiama Punty, ed è stata creata con cura da Lorenzo Cerato"
    ),
    MockPostItData(
        title: "La Tavola Periodica",
        categoryName: "Chimica",
        hue: 130,
        content: "Ordinamento elementi per numero atomico crescente. Gruppi (colonne) = proprietà simili, Periodi (righe) = livelli energetici. Importante: elementi inerti (nobile gas) e metalli alcalini reattivi."
    ),
    MockPostItData(
        title: "Cartesio",
        categoryName: "Filosofia",
        hue: 160,
        content: "\"Cogito ergo sum\" = punto di partenza di certezza conoscitiva. Metodo: dubbio metodico → eliminare credenze non certe. Fondazione razionalismo moderno."
    ),
    MockPostItData(
        title: "Brainstorming Random",
        categoryName: "Creatività",
        hue: 250,
        content: "Idee buttate giù veloci:\n- Un quaderno che trascrive i pensieri!\n- Una AI che organizza la giornata\n- Spazio studio virtuale con avatar"
    ),
    MockPostItData(
        title: "Seconda Guerra Mondiale",
        categoryName: "Storia",
        hue: 20,
        content: "Inizio: 1939 con invasione Polonia da parte della Germania. Fasi: espansione nazista, svolta Stalingrado, sbarco Normandia 1944. Fine: 1945 resa Germania e bombe atomiche sul Giappone."
    ),
    MockPostItData(
        title: "Struttura del DNA",
        categoryName: "Biologia",
        hue: 130,
        content: "DNA = doppia elica (Watson & Crick). Base azotate: A-T, C-G (legami idrogeno). Funzione: contenere info genetiche. Replicazione semiconservativa: ogni nuova molecola ha un filamento vecchio + uno nuovo."
    ),
    MockPostItData(
        title: "Metafora nella poesia",
        categoryName: "Italiano",
        hue: 0,
        content: "Figura retorica → associazione di due concetti lontani. Esempio: 'mare della vita'. Funzione: dare immagini più forti, esprimere emozioni in modo indiretto."
    )
]

// Mock PostIt View that accepts mock data
struct MockPostIt: View {
    let mockData: MockPostItData
    
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .pillowMaterial(shadow: false)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
            
            VStack {
                Spacer(minLength: 30)
            
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.Radius.small - 8)
                        .postItMaterial(hue: mockData.hue / 360)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                        .padding(.top, 4)
                    
                    //Post it content
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            //Category
                            Text(mockData.categoryName.uppercased())
                                .font(.custom("Patrick Hand", size: 15))
                                .foregroundStyle(Color(hue: mockData.hue / 360,
                                                       saturation: Theme.Saturation.primary,
                                                       brightness: Theme.Brightness.primary))
                            
                            // Title
                            Text(mockData.title)
                                .fontWeight(.semibold)
                                .foregroundStyle(.black)
                                .font(.system(size: 15))
                                .lineLimit(2)

                            // Content
                            Text(mockData.content)
                                .font(.system(size: 8))
                                .opacity(0.7)
                                .foregroundStyle(Color(hue: mockData.hue / 360,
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
        .frame(width: 150, height: 165)
        .overlay(alignment: .top) {
            PinOverlay(hue: mockData.hue)
        }
    }
}

struct PinOverlay: View {
    let hue: Double
    
    var body: some View {
        ZStack(alignment: .bottom) {
            Circle()
                .frame(width: 16)
                .shadow(
                    color: Color(
                        hue: hue / 360,
                        saturation: Theme.Saturation.primary,
                        brightness: Theme.Brightness.primary
                    ),
                    radius: 4, x: 2, y: 2
                )
                .offset(y: -2)
            
            Image("Pin")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 22)
                .hueRotation(Angle(degrees: hue))
        }
        .offset(y: -8)
    }
}

struct LandingView: View {
    var onContinueTapped: () -> Void
    
    @State private var titleProgress: CGFloat = 0
    @State private var postItOpacity: CGFloat = 0
    @State private var logoOpacity: CGFloat = 0
    @State private var buttonOpacity: CGFloat = 0
    
    var body: some View {
        VStack(spacing: 6) {
            //Logo
            HStack {
                Spacer()
                Image("BlackLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                Spacer()
            }
            .padding(.vertical)
            .padding(.top, 10)
            .opacity(logoOpacity)
            
            Text("Gli appunti che si scrivono da soli.")
                .textRenderer(TitleTextRenderer(progress: titleProgress))
                .font(.largeTitle)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
                .frame(width: 300)
            
            Spacer()
            
            // Three mock PostIts placed vertically
            VStack(spacing: 16) {
                ForEach(0..<3) { rowIndex in
                    AutoScrollingRow(
                        items: Array(mockPostItData.dropFirst(rowIndex * 5).prefix(5)),
                        speed: [0.014, 0.015, 0.016][rowIndex], // velocitÃ  diverse
                        direction: rowIndex == 1 ? -1 : 1,   // la seconda riga va al contrario
                        offset: CGFloat(rowIndex * 30)
                    )
                    .opacity(postItOpacity)
                    .animation(.smooth(duration: 1.2).delay(0.2 + Double(rowIndex) * 0.3), value: postItOpacity)
                }
            }
            .offset(y: 30)
        }
        .background {
            ZStack {
                Rectangle()
                    .fill(
                        ImagePaint(
                            image: Image("Paper"),
                            sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                            scale: 0.5
                        )
                        .opacity(0.4)
                    )
                    .ignoresSafeArea()
                
                NotebookLines()
            }
        }
        .overlay {
            ZStack(alignment: .bottom) {
                Fog()
                
                Button(action: {
                    onContinueTapped()
                }) {
                    Text("Inizia Ora")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(height: 54)
                        .padding(.horizontal, 100)
                        .background(
                            Capsule()
                                .fill(.black)
                                .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                        )
                }
                .opacity(buttonOpacity)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(0.35))
            
            withAnimation(.smooth(duration: 1.5)) {
                postItOpacity = 1
                logoOpacity = 1
                buttonOpacity = 1
            }
            
            withAnimation(.smooth(duration: 3).delay(0.5)) {
                titleProgress = 1
            }
        }
    }
    
    private func Fog() -> some View {
        VStack {
            Spacer()
            LinearGradient(
                gradient: Gradient(colors: [.clear, Color(.systemBackground)]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
        }
    }
    
    private func NotebookLines() -> some View {
        Canvas { context, size in
            let lineSpacing: CGFloat = 32
            let lineCount = Int(size.height / lineSpacing) + 1

            for i in 0..<lineCount {
                let y = CGFloat(i) * lineSpacing + 10
                let start = CGPoint(x: 5, y: y)
                let end = CGPoint(x: size.width - 5, y: y)

                var path = Path()
                path.move(to: start)
                path.addLine(to: end)

                context.stroke(
                    path,
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: .gray.opacity(0), location: 0),
                            .init(color: .gray.opacity(0.3), location: 0.25),
                            .init(color: .gray.opacity(0.3), location: 0.75),
                            .init(color: .gray.opacity(0), location: 1)
                        ]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: size.width, y: 0)
                    ),
                    lineWidth: 0.5
                )
            }
        }
    }
}

struct AutoScrollingRow: View {
    let items: [MockPostItData]
    let speed: Double
    let direction: Int  // 1 = sinistra, -1 = destra
    let offset: CGFloat

    @State private var xOffset: CGFloat = 0

    var body: some View {
        InfiniteScroller(
            contentWidth: 150*5 + 20*5,
            speed: speed,
            direction: direction
        ) {
            HStack(spacing: 20) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, mock in
                    MockPostIt(mockData: mock)
                }
            }
            .frame(height: 180)
        }
    }
}

struct InfiniteScroller<Content: View>: View {
    var contentWidth: CGFloat
    var speed: Double
    var direction: Int
    var content: (() -> Content)
    
    @State
    var xOffset: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    content()
                    content()
                }
                .offset(x: xOffset, y: 0)
        }
        .disabled(true)
        .onAppear {
            let duration = 1.0 / speed
            
            if direction == 1 {
                // Scrolling left: start at 0, go to -contentWidth
                xOffset = 0
                withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
                    xOffset = -contentWidth
                }
            } else {
                // Scrolling right: start at -contentWidth, go to 0
                xOffset = -contentWidth
                withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
                    xOffset = 0
                }
            }
        }
    }
}
