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
        "配備輸送船数" => { tr => "Transports", desc => "Number of deployed shipping vessels, Cargo ships in area" },
        "予想獲得資源" => { tr => "Expected Gain", desc => "Expected acquisition resources (Daily Resource Generation) Fuel, Ammo, Steel, Bauxite per map hex" },
        "海上護衛艦隊" => { tr => "Escort fleet", desc => "Maritime Escort Fleet" },
        "回航中"          => { tr => "At Sea", desc => "map screen, tankers at sea, apparently, but also used elsewhere" },
        "未配備"          => { tr => "No Escort", desc => "Undeployed - one char too long, really need to add glyph aliasing here too" },

        # 艦隊   状態   艦種   艦船名    Lv    耐久   火力   対空   速カ
        # ship table headers
        "艦隊" => { tr => "Fleet", desc => "Fleet Number. Defines which fleet the ship is assigned to. try with adding space at begin for formatting. further adjustements pending results." },
        "状態" => { tr => "State", desc => "Status/Condition of current fleet (red is has acted, blue is on expedition, blue is (maybe) 'on deployment', and blue is at sea again)" },
        "艦種" => { tr => "Class", desc => "Ship Class - maybe 'Hull'" },
        "艦船名" => { tr => "Ship Name", desc => prefer "Ship Name" over "name" - requires font substitution. },
        # Lv - Obviously no need to translate
        "耐久" => { tr => "Health", desc => "Use Health for clarity as it is already used in other locations. is easier to use "Health" if we can resize it slightly than it would be for changing all the previous uses." },
        "火力" => { tr => "ATK", desc => "Firepower or ATK, I am still shying from FP or ATK though - Seriosuly this should be easy. The Kanji is literally Fire and Power" },
        "対空" => { tr => "AA", desc => "Anti-air or Air Defense" },
        "速力" => { tr => "Speed", desc => "Try Speed instead of SPD as I would like to check table formatting." },
        #[1:06 AM] Knofbep: the damage shows up 2nd to last column
        #[1:06 AM] Knofbep: next to the heart lock
        # https://cdn.discordapp.com/attachments/235919493686231051/522193240510693396/2018-12-11-182050.png
        # https://cdn.discordapp.com/attachments/235919493686231051/522203328923435018/2017-05-02-221035.jpg

        "新しい週になりました！" => { tr => "A new week is here!", desc => "weekly resource bonus" },
        "新しい月、　　　となりました！" => { tr => "A new month,　　　, is here!", desc => "the month is rendered as a separate string into the gap" },

        "ターンを終了しますか？" => { tr => "Do you want to end your turn?", desc => "Quick Turn End by hitting Square - performed on Operations Screen." },
        "ターン終了" => { tr => "End of Turn", desc => "Quick Turn End, hit Square to confirm" },
        "[12c112]ターン終了[-]" => { tr => "[12c112]End of Turn[-]", desc => "Quick Turn End, hit Square to confirm" },

        # Enemy Raiding
        # these are embedded in sharedassets5/Atlas_RaderHukidashi.tex
        # 護衛艦損傷！        - Escort ship damage! #
        # 輸送船×1隻喪失！    - Transport ship x 1 lost!
        # 輸送船×13隻喪失！   - Transport ship x 13 lost!, example 2
        "護衛艦" => { tr => "Escort", desc => "could use the word 'ship' in there, but too long, need font replacement" },
        "輸送船" => { tr => "Transport", desc => "could use the word 'ship' in there, but too long, need font replacement" },

        # Expedition completion screen (these are probably art)
        # 獲得ボーナス        - Acquisition bonus # can't find as text
        # 海域EXP            - Marine area EXP # can't find as text
        # （基本経験値）       -(Basic experience value) # only as part of a longer text in Assembly-CSharp\local\models\battle\BattleResultModel.cs
        "獲得アイテム" => { tr => "Earned items", desc => "followed by icons and numbers which don't need translation" },
        
        "単縦陣" => { tr => "LineAhead", desc => "and another one that needs font replacement" },
        
        
        # 獲得可能資材 - "Materials Available" [OC] that means out of context and i reserve the right to edit later.
        # 残り輸送船数 - "Ships Remaining" [OC]
        # 必要輸送船数 - "Required Number of Ships" [OC]
        
        # Compass fairy with magic hat
        # https://cdn.discordapp.com/attachments/235919493686231051/523259704890097675/2018-12-05-071704.png
        # Compass fairy with bob haircut
        # https://cdn.discordapp.com/attachments/235919493686231051/523259707331313713/2018-12-05-102944.png
        # ここっ - "Here!" but with exertion.
        # Compass fairy with chick on head
        # https://cdn.discordapp.com/attachments/235919493686231051/523259713480163328/2018-12-13-232523.png
        # はやくはやくー！ - "Hurry! Hurry!" - i may localize it a little better. "C'mon! Hurry up!" alternate, more localized. Kind of like it myself.
        # えいえいえーいっ - "" I need to see it in use for flavour. Knofbath translation does not feel right at this time.
        # とまれ一つ - "And Another One" i will come back to this one. more context needed.
        # Compass fairy who is sleepy
        # https://cdn.discordapp.com/attachments/235919493686231051/523259716009328658/2018-12-14-010022.png
        # えー？らしんばん、まわすのー？ - "Uh? You want me to spin the compass?" or "Spin The Compass Please" - this is extremely localized. for a more literal use, "What? Spin the compass." or maybe, "What? Spin The Compass Already."
        # https://cdn.discordapp.com/attachments/235919493686231051/523021829737283585/2018-12-14-010344.png
        # 。。。ん。         -  "...un!" - grunt like sound - [Previous is Depriciated - and context matters : "Huh?" -  Literally "....n." - Maybe use "Wha?" [t intentioanlly omitted]]
        # https://cdn.discordapp.com/attachments/235919493686231051/523021901270876172/2018-12-14-010056.png
        # 。。。。。。あい    -  "...huhn." - Literally "...ai" - Or, maybe she is just making a sound. I am going to play with this some.
        
        # 艦隊の針路を選択できます。 - "Plot the fleets course."
        # 提督、どちらの針路を選択しますか？ - "Admiral, pick a course?" could be "Admiral, which course do you prefer?"

        # この艦隊で出撃しますか？ - "Sortie this fleet?"
        # ※艦娘保有数が上限に近いため、新しい艦娘と邂逅できない可能性があります。 - "※If you have too many Ship Girls, there is a possibility of not getting a Ship Girl reward." - Edited for consistency. 
        # ※艦娘保有数が上限に達しているため、新しい艦娘との邂逅はできません。    - "※You have reached your limit of Ship Girls and can not accept your reward." - red, ships full
        # https://cdn.discordapp.com/attachments/235919493686231051/523300790283272234/2018-12-14-194114.png
        # I want to point out, the symbol ※ is used as a Bullet Point Mark.
        # Example: https://i.imgur.com/Z6yQfbF.png
        
        # https://cdn.discordapp.com/attachments/235919493686231051/523030725616992267/2018-12-14-005011.png
        # 補給してよろしいですか？ - "Resupply with the following?" - this is more localized.
        # 必要燃料数 - "Fuel Required" - maybe "Needed"?
        # 必要弾薬数 - "Ammunition Required" - maybe "Needed". If after testing "Ammunition Required" does not fit well, switch to "Ammo Required". I would prefer to not be sloppy if we do not have to be though.
        
        # 接近            - "Approach"
        # 離脱            - "Escape" - Withdraw, Escape or Retreat
        # 航空攻撃         - "Aerial Attack" - Air Strike 
        # 砲撃            - "Shelling" - Bombard could work as well. 
        # 対潜攻撃         - "ASW" - Anti-submarine attack or Anti-submarine warfare(ASW)
        # 突撃（接近+砲撃） - "Assault (Approach + Shelling)" - Charge, increase accuracy while decreasing evasion
        # 雷撃            - "Torpedo" - can be opener and closer if ships have right equipment or are high-level subs
        # 回避            - "Evade" - no attack, Evasion
        # 統射            - "Coordinated Shelling" Tough one. It literally breaks down into Unified Archery. For now, I am going to go with Coordinated Shelling to see how it fits - Radar-coordinated Shelling
        #           ** I have updated these to reflect \resources\Textures\info6_set.tex.png ** these are final translations between 接近 and 統射
        
        # 制空権確保         - "Air Secured" - Air Supremacy or Air Superiority Ensured
        # 航空優勢          - "Air Advantage" - Air Superiority
        # 制空権喪失         - "Air Disadvantage" - Air Incapability or Air Superiority Lost
        
        # 装備数が保有上限に達し開発できません - "Equipment storage full, can not develop any more." warning message when constructing ships
        # 装備の保有上限に達しています        - "Equipment storage full." warning message when claiming ships
        # 艦が保有上限に達し建造できません     -  "Ship Girl storage full, can not construct any more." warning message when constructing ships
        
    );
}
