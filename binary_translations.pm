package binary_translations;
use strictures 2;

1;

sub data {
    return (
        "選択"                                     => { tr => "Select", desc => "explains numpad", },
        "提督コマンド"                         => { tr => "Admiral Cmd", },
        "戦略へ"                                  => { tr => "Strategy", },
        "戦略へ	"                                 => { tr => "Strategy", },
        "決定"                                     => { tr => "Choose", },
        "戻る"                                     => { tr => "Back", },
        "戻る　　決定"                         => { tr => "Back  Choose", },
        "選択　　戻る　　決定"             => { tr => "Select  Back  Choose", },
        "作戦難易度を選択してください" => { tr => "Please select strategy difficulty level", },
        "提督名入力"                            => { tr => "Admiral Name", desc => "(this had to be shortened)", },

        "貴官の提督名をお知らせ下さい。\n（１２文字まで入力可能です）" => {
            tr => "Please choose your Admiral's name.\n(Up to 12 characters can be entered.)",
            ok => 'level5/level5_00004.-6 196'
        },

        "配備輸送船数" => { tr => "Transport ships", desc => "Number of deployed shipping vessels, Cargo ships in area" },
        "予想獲得資源" => { tr => "Resource Gain", desc => "Fuel, Ammo, Steel, Bauxite per map hex" },
        "海上護衛艦隊" => { tr => "Escort Fleet", desc => "Maritime Escort Fleet" },

        "回航中"          => { tr => "At Sea", desc => "map screen, tankers at sea, apparently, but also used elsewhere" },
        "未配備"          => { tr => "No Escort", desc => "Undeployed - one char too long, really need to add glyph aliasing here too" },

        # 艦隊   状態   艦種   艦船名    Lv    耐久   火力   対空   速カ
        # 1st column is whether they are assigned to a fleet, 2nd is the current state(at sea/has acted), ship type, ship name, Lv, Armor, Firepower, Anti-Air, and Speed
        # 艦隊 - "Fleet" : Fleet Number. Defines which fleet the ship is assigned to.
        # 状態 - "State" : Status/Condition of current fleet
        # 艦種 - "Class" : Ship Class - maybe "Hull"
        # 艦船名 - "Name" : Ship Name - go with Name
        # Lv - Obviously no need to translate
        # 耐久 - "Health" : Hit Points or Health I definitely prefer not to use generic HP for clarity
        # 火力 - "FP" : Firepower or ATK, I am still shying from FP or ATK though - Seriosuly this should be easy. The Kanji is literally Fire and Power
        # 対空 - "AA" : Anti-air or Air Defense
        # 速カ - "SPD" : Speed
        #[1:06 AM] Knofbep: i think i was wrong about the 2nd column, it's probably just for at-sea
        #[1:06 AM] Knofbep: the damage shows up 2nd to last column
        #[1:06 AM] Knofbep: next to the heart lock
        # https://cdn.discordapp.com/attachments/235919493686231051/522193240510693396/2018-12-11-182050.png
        # https://cdn.discordapp.com/attachments/235919493686231051/522203328923435018/2017-05-02-221035.jpg
        
        # 新しい週になりました！ _shii_ninarimashita! maybe here or in csharp, weekly resource bonus
        # 新しい月、霜月  となりました ! - "A new month, September, is here!" or, "...has arrived." - Monthly Resource Bonus
        # 新しい月、師走  となりました ! - "A new month, December, is here!" or, "...has arrived." - Monthly Resource Bonus, example 2
        
        # ターンを終了しますか？   - "Do you want to end your turn?" - Quick Turn End by hitting Square - performed on Operations Screen.
        # ターン終了             - "End of Turn"-  Quick Turn End, hit Square to confirm
        
        # Enemy Raiding
        # 護衛艦損傷！        - Escort ship damage!
        # 輸送船×1隻喪失！    - Transport ship x 1 lost!
        # 輸送船×13隻喪失！   - Transport ship x 13 lost!, example 2
        # 予想獲得資源        - Expected acquisition resources (Daily Resource Generation)
        
        # Expedition completion screen
        # 獲得ボーナス        - Acquisition bonus
        # 海域EXP            - Marine area EXP
        # （基本経験値）       -(Basic experience value)
        # 獲得アイテム        - Earned items (followed by icons and numbers which don't need translation)
        
        # Map screen
        # どこに進む？        - "Where do you want to go?" or " Where to now?" - Where do you go?
        
        # Compass Fairy
        # よーし、らしんばんまわすよー！   - "Alright, I'll spin the compass!"
        # えいっ               - "Eh!" - it is a sound uttered/made when someone is exerting force, or throwing something. you would be best ignoring the "っ" for now. It is not a tsu. "つ" is. I am nt reallt set to explain sokuon and glottal stops.
        # それっ               - "Take That!" or "That!" - can also use "This". remember implied words. once more with the っ. 
        
        # Battle formation screen
        # 陣形を選択してください。- Please select the formation.
        # 単縦陣               - Line Ahead
        # 複縦陣               - Double Line
        # 輪形陣               - Diamond
        # 梯形陣               - Echelon
        # 単横陣               - Line Abreast - these are all the accepted translations already. so yes.
        
    );
}
