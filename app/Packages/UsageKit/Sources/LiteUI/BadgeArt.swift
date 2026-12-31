/// The badges' pictures, eleven dots square.
extension Badge {
    var art: PixelArt {
        PixelArt(rows: rows)
    }

    private var rows: [String] {
        switch self {
        case .firstWin:
            ["...........", ".Y..Y..Y...", ".Y.YYY.Y...", ".YYYYYYY...", ".YYRYRYY...", ".YYYYYYY...", "...........",
             "..WWWWW....", "..WWWWW....", "...........", "..........."].map(Self.centred)
        case .warmUp:
            ["...........", "....R......", "...RR......", "...RRR.....", "..RROR.R...", "..ROORRR...", ".RROYORR...", ".ROYYYOR...",
             ".ROYWYOR...", "..RYWYR....", "..........."].map(Self.centred)
        case .wildfire:
            ["....R...R..", "R...RR..RR.", "RR.RRR.RRR.", "RRRROR.RORR", "ROROORRROOR", "ROOOYORROYR", "ROYOYYOOYYR", "OYYYYYYYYYO",
             "OYWYYWYYWYO", ".YWWWWWWWY.", "..........."]
        case .billion:
            ["...YYYYY...", "..YYYYYYY..", ".YYOYYYYYY.", "YYOYYWYYYYY", "YYOYWWYYYYY", "YYOYYWYYYYY", "YYOYYWYYYYY", "YYOYWWWYYYY",
             ".YYOYYYYYY.", "..YYYYYYY..", "...YYYYY..."]
        case .week:
            ["...........", ".P..P...P..", ".PPPPPPPPP.", ".PWWWWWWWP.", ".PWCWCWCWP.", ".PWWWWWWWP.", ".PWCWCWCWP.", ".PWWWWWCWP.",
             ".PPPPPPPPP.", "...........", "..........."]
        case .month:
            ["...........", ".G..G...G..", ".GGGGGGGGG.", ".GCCCCCCCG.", ".GCCCCCCCG.", ".GCCCCCCCG.", ".GCCCCCCCG.", ".GCCCCCCCG.",
             ".GGGGGGGGG.", "...........", "..........."]
        case .hatTrick:
            ["...........", "....DDDD...", "....DDDD...", "....RRRR...", "..DDDDDDDD.", "...........", ".DD....DD..", ".RR....RR..",
             "DDDD..DDDD.", "...........", "..........."]
        case .fullHouse:
            ["...........", ".....O.....", "....OOO....", "...OOOOO...", "..OOOOOOO..", ".PPPPMMMMM.", ".PPPPMMMMM.", ".PPWPMMWMM.",
             ".PPPPMMMMM.", ".PPPPMMMMM.", "..........."]
        case .heavyHand:
            ["...........", "..OOOOOOO..", ".OOOOOOOOO.", ".OBOBOBOBO.".replacing("B", with: "D"), ".OOOOOOOOO.", ".OOOOOOOO..",
             "..OOOOOOO..", "...WWWWW...", "...RRRRR...", "...WWWWW...", "..........."]
        case .unstoppable:
            ["......YYY..", ".....YYY...", "....YYY....", "...YYY.....", "..YYYYYYY..", ".....YYY...", "....YYY....", "...YYY.....",
             "..YYY......", "..YY.......", ".Y........."]
        case .blackBelt:
            ["...........", "...........", "DDDDDDDDDDD", "KKKKKKKKKKK", "DDDDKKKDDDD", "...DKKKD...", "...KD.DK...", "..KKD.DKK..",
             "..KK...KK..", "..YY...YY..", "..........."]
        case .bossSlayer:
            ["..WWWWWWW..", ".WWWWWWWWW.", "WWWWWWWWWWW", "WDDDWWWDDDW", "WDRDWWWDRDW", "WDDDWDWDDDW", ".WWWDDDWWW.", "..WWWWWWW..",
             "..WDWDWDW..", "..WWWWWWW..", "..........."]
        }
    }

    /// Moves a picture drawn at the left into the middle.
    private static func centred(_ row: String) -> String { "." + row.dropLast() }
}
