# The hair a PROFILE tells of: every cut, texture and quirk the game's stylists sell, and the
# picture each one has (pictures/looks/hair; the colored parts in pictures/looks/accents).
module LodeLookDoll
  module Hair
    module_function

    # Compared in lower case, hyphens as spaces, "his" and "her" as "their".
    def plain(text) = text.downcase.tr('-', ' ').gsub(/\b(?:his|her|your)\b/, 'their').gsub(/\s+/, ' ').strip

    # How far down each length reaches: in head widths below the crown (to choose a picture), and
    # on the doll: the share of the way from the neck to the soles, or from the eyes to the neck.
    LENGTHS = {
      'scalp' => [1.1, nil], 'ear' => [1.0, [:face, 0.45]], 'jaw' => [1.2, [:face, 0.85]], 'chin' => [1.35, [:face, 1.0]], 'neck' => [1.5, [:body, 0.03]],
      'shoulder' => [1.8, [:body, 0.075]], 'collarbone' => [1.9, [:body, 0.09]], 'long' => [2.6, [:body, 0.18]], 'midback' => [2.7, [:body, 0.2]],
      'lowback' => [3.4, [:body, 0.27]], 'verylong' => [3.6, [:body, 0.29]], 'waist' => [3.8, [:body, 0.32]], 'hip' => [4.7, [:body, 0.42]],
      'thigh' => [5.6, [:body, 0.55]], 'knee' => [6.8, [:body, 0.68]], 'calf' => [7.9, [:body, 0.8]], 'ankle' => [9.0, [:body, 0.91]], 'heel' => [9.4, [:body, 0.955]]
    }.freeze

    # name => [picture, length]
    CUTS = {
      'balding' => %w[c_balding scalp], 'chin length' => %w[c_chin_length chin], 'cropped' => %w[c_cropped scalp],
      'haphazardly cut' => %w[c_haphazardly_cut neck], 'hip length' => %w[c_hip_length hip], 'long' => %w[c_long long],
      'mid back length' => %w[c_mid_back_length midback], 'nape length' => %w[c_nape_length neck], 'neck length' => %w[c_neck_length neck],
      'raggedly cut' => %w[c_raggedly_cut neck], 'receding' => %w[c_receding scalp], 'shaven head' => %w[c_shaven_head scalp], 'short' => %w[c_short scalp],
      'shoulder length' => %w[c_shoulder_length shoulder], 'thinning' => %w[c_thinning scalp], 'tonsured' => %w[c_tonsured scalp],
      'unevenly cut' => %w[c_unevenly_cut neck], 'very long' => %w[c_very_long verylong], 'very short' => %w[c_very_short scalp],
      'waist length' => %w[c_waist_length waist], 'angle cut' => %w[c_angle_cut neck], 'ankle length' => %w[c_ankle_length ankle],
      'asymmetric cut' => %w[c_asymmetric_cut neck], 'bob cut' => %w[c_bob_cut chin], 'close cropped' => %w[c_close_cropped scalp],
      'collarbone length' => %w[c_collarbone_length collarbone], 'crown cropped' => %w[c_crown_cropped scalp], 'curtain cut' => %w[c_curtain_cut chin],
      'dagger shorn' => %w[c_dagger_shorn scalp], 'ear length' => %w[c_ear_length ear], 'haphazardly sheared' => %w[c_haphazardly_sheared scalp],
      'heel length' => %w[c_heel_length heel], 'hip sweeping' => %w[c_hip_sweeping hip], 'jaw length' => %w[c_jaw_length jaw],
      'lower back length' => %w[c_lower_back_length lowback], 'lower neck length' => %w[c_lower_neck_length neck], 'neck grazing' => %w[c_neck_grazing neck],
      'razor trimmed' => %w[c_razor_trimmed scalp], 'rounded' => %w[c_rounded chin], 'sharply cut' => %w[c_sharply_cut chin],
      'short cropped' => %w[c_short_cropped scalp], 'shoulder dusting' => %w[c_shoulder_dusting shoulder],
      'slightly grown out' => %w[c_slightly_grown_out neck], 'soft edge cut' => %w[c_soft_edge_cut shoulder], 'unevenly shorn' => %w[c_unevenly_shorn neck],
      'unevenly sliced' => %w[c_unevenly_sliced neck], 'wispy cut' => %w[c_wispy_cut shoulder]
    }.freeze
    # Words of one's own (a verified alteration can say anything).
    OWN_CUTS = [[/\bheel|\bfloor/, %w[c_heel_length heel]], [/\bankle/, %w[c_ankle_length ankle]], [/\bcalf/, %w[c_ankle_length calf]],
                [/\bknee/, %w[c_ankle_length knee]], [/\bthigh/, %w[c_hip_length thigh]], [/\bhip\b/, %w[c_hip_length hip]], [/\bwaist/, %w[c_waist_length waist]],
                [/\blower back/, %w[c_lower_back_length lowback]], [/\bback\b/, %w[c_mid_back_length midback]], [/\bcollar ?bone/, %w[c_collarbone_length collarbone]],
                [/\bshoulder/, %w[c_shoulder_length shoulder]], [/\bneck\b|\bnape\b/, %w[c_neck_length neck]], [/\bjaw\b/, %w[c_jaw_length jaw]],
                [/\bchin\b/, %w[c_chin_length chin]], [/(?<!side )shaven|stubble/, %w[c_shaven_head scalp]], [/patchy|bald/, %w[c_balding scalp]],
                [/ragged|irregular|uneven|haphazard/, %w[c_raggedly_cut neck]], [/cropped|pixie|buzz|sheared|shorn/, %w[c_cropped scalp]]].freeze
    # A head this bare stays so, whatever is said of the rest; the cuts after them are shapes of
    # their own, which a texture does not change.
    BARE = %w[c_balding c_receding c_shaven_head c_thinning c_tonsured].freeze
    SHAPED = %w[c_angle_cut c_asymmetric_cut c_bob_cut c_crown_cropped c_curtain_cut c_dagger_shorn c_razor_trimmed c_rounded c_sharply_cut].freeze

    TEXTURES = %w[
      blonde_highlighted braided brittle bushy cascading choppy clumpy copper_tinged crimson_tipped curly dried_out ebon_striped fine flowing frizzy glossy
      greasy lank layered limp loose lush matted peppered razor_cut ringleted ropy shaggy sheared shiny silky sleek sparse spiked straight stringy sun_bleached
      sun_damaged sun_tinted tangled thick tied_back tousled unkempt unruly untamed upswept very_thick voluminous wavy wiry blade_straight bristly coarse coiled
      crinkly dampened dense dry_textured dull flat lightly_kinked listless loosely_curled loosely_knotted loosely_tousled oil_slicked oily pin_straight
      rope_textured salt_matted satiny scraggly side_braided side_shaved simply_plaited spiral_curled straggly subtly_kinked thread_thin tightly_curled undulant
      velvety_soft
    ].to_h { |k| [k.tr('_', ' '), "t_#{k}"] }.freeze
    OWN_TEXTURES = [[/plaited|braid/, 't_braided'], [/ringlet/, 't_ringleted'], [/curl/, 't_curly'], [/\bspik/, 't_spiked'], [/kink|coil/, 't_coiled'], [/frizz/, 't_frizzy'],
                    [/wind ?(?:swept|blown)|uncombed|wild/, 't_untamed'], [/wav[ey]/, 't_wavy'], [/lustrous|gloss/, 't_glossy'], [/smooth/, 't_sleek'], [/wisp/, 't_fine'],
                    [/undercut|shaven sid|side shaven/, 't_side_shaved']].freeze
    # A texture drawn on short hair, on hair that is long, and the other way around; nil: the cut's own picture.
    ON_LONG = { 't_choppy' => 't_layered', 't_razor_cut' => 't_layered', 't_shaggy' => 't_layered', 't_sheared' => nil, 't_brittle' => 't_dried_out', 't_bristly' => 't_dried_out',
                't_wiry' => 't_dried_out', 't_dry_textured' => 't_dried_out', 't_tousled' => 't_loose', 't_loosely_tousled' => 't_loose', 't_unkempt' => 't_tangled',
                't_unruly' => 't_untamed', 't_dull' => 't_listless', 't_oil_slicked' => 't_oily', 't_straggly' => 't_scraggly', 't_spiked' => 't_spiked', 't_upswept' => 't_upswept',
                't_crinkly' => 't_lightly_kinked', 't_tightly_curled' => 't_curly' }.freeze
    CURLS = %w[t_curly t_frizzy t_ringleted t_coiled t_loosely_curled t_spiral_curled t_tightly_curled t_crinkly].freeze
    WAVES = %w[t_wavy t_cascading t_flowing t_loose t_lush t_undulant t_voluminous t_lightly_kinked t_subtly_kinked].freeze
    ROUGH = %w[t_bushy t_tangled t_matted t_untamed t_scraggly t_clumpy t_dried_out t_salt_matted t_sun_damaged].freeze
    PLAITS = %w[t_braided t_ropy t_rope_textured t_side_braided t_simply_plaited].freeze # these stay plaited, even if not as long
    # The same on hair cut short: [as short as it gets, down to the neck].
    ON_SHORT = [[CURLS, %w[c_curly_short c_curly_chin]], [WAVES, %w[c_wavy_short c_wavy_chin]], [ROUGH, %w[t_tousled t_unkempt]]].flat_map { |ks, v| ks.map { |k| [k, v] } }.to_h.freeze

    # What follows "hair": the stylists' own words => picture. The colors of COLORED are in it as well.
    QUIRKS = {
      'worn in a fringe around a hairless crown' => 'bald_crown_with_perimeter_fringe', 'held back in a ponytail with a simple band' => 'banded_ponytail',
      'bound by blonde highlighted braids' => 'blonde_highlighted_binding_braids', 'worn in a bun' => 'bun', 'with a stripe of longer spiky hair down the center of their head' => 'central_spiked_ridge',
      'worn in a chignon' => 'chignon', 'bound by copper touched braids' => 'copper_binding_braids', 'with curled asymmetrical bangs' => 'curled_asymmetric_bangs',
      'worn in a mass of riotous corkscrew curls' => 'dense_corkscrews', 'tucked neatly behind their ears' => 'ear_tuck', 'worn in elaborate braids' => 'elaborate_braids',
      'cut uncompromisingly short' => 'extremely_short_cut', 'styled in face framing, feathery layers' => 'feathered_face_frame', 'worn in many thin braids' => 'fine_braids_throughout',
      'worn in thin braids at the temples' => 'fine_temple_braids', 'worn in a myriad of shell beaded braids' => 'full_shell_beaded_braids',
      'that cascades in a subtly gold sheened curtain' => 'gold_sheen_curtain', 'with a large bald spot' => 'large_bald_spot', 'up swept into loose corkscrew ringlets' => 'loose_corkscrew_updo',
      'framing their face in a disheveled, carefree style' => 'messy_face_frame', 'worn in two pigtails' => 'pigtails', 'worn in a ponytail' => 'ponytail',
      'with shell beaded braids scattered throughout' => 'scattered_shell_braids', 'shaved at the temples' => 'shaved_temples', 'worn in a sheared pixie style' => 'sheared_pixie',
      'with short up swept bangs' => 'short_upswept_bangs', 'falling to their shoulders in tight banana curls' => 'shoulder_length_banana_curls',
      'arranged in a side swept tumble of curls' => 'side_swept_curls', 'worn in a single braid' => 'single_braid', 'falling to their shoulders in gentle waves' => 'soft_shoulder_waves',
      'with delicate layering in the back' => 'subtle_back_layers', 'swept back from the temples' => 'swept_back_temples', 'up swept into a riotous mass of spikes atop their head' => 'tall_crown_spikes',
      'gathered from the temples into a half ponytail' => 'temple_half_ponytail', 'with thick side swept bangs' => 'thick_side_bangs',
      'tied back in a myriad of thin ropy strands' => 'thin_rope_strands_tied_back', 'worn in two ponytails' => 'twin_ponytails', 'worn in a mass of unruly curls' => 'unruly_curls',
      'in a wild miasma of tangles' => 'wild_tangles', 'falling in untamed waves' => 'wild_waves', 'that sticks out in all directions' => 'all_direction_tufts',
      'with asymmetrically cut bangs' => 'asymmetric_bangs', 'striped with bands of black tones' => 'black_bands', 'pulled back into a web of multitudinous braids' => 'braid_web',
      'parted straight down the middle' => 'center_part', 'cropped close with a jagged fringe' => 'close_crop_with_jagged_fringe',
      'braided into tight, skull hugging rows ending in coiled knots at the nape' => 'close_rows_with_nape_knots', 'twisted into coarse ropey locks' => 'coarse_rope_locks',
      'arranged in a riotous heap of tumbling corkscrew curls' => 'corkscrew_pile', 'that sits atop their head in a mass of snarls and tangles' => 'crown_tangles',
      'woven in thin, symmetrical rows that curve around their crown' => 'curved_symmetrical_rows', 'accented by long bangs cut to feather around their face' => 'feathered_long_bangs',
      'pulled into a twist of five stranded braids' => 'five_strand_braid_twist', 'gathered into silk wrapped coils pressed flat against the contour of their scalp' => 'flat_silk_wrapped_coils',
      'clumped together in greasy half rolled spirals' => 'greasy_partial_spirals', 'slicked down in a straight, greasy line' => 'greasy_straight_slick_back',
      'pulled back into a half ponytail' => 'half_ponytail', 'that hangs down in a tangled mass of snarls and knots' => 'hanging_knotted_tangles',
      'accented by hemp tied braids' => 'hemp_bound_braids', 'with a fringe of jaggedly cut bangs' => 'jagged_bangs',
      'knotted into a haphazard crown of locks along their forehead' => 'knotted_forehead_crown', "massed into a knotted rat's nest" => 'knotted_mat',
      'cropped short on the left side' => 'left_crop', 'with extra long tufts behind their ears' => 'long_ear_tufts', 'cut with long, fringed bangs' => 'long_fringe',
      'hanging down in loose curls' => 'loose_curls', 'with loosely woven strands wound about their head like a crown' => 'loose_woven_crown',
      'shaved short along the bottom half' => 'lower_half_shaved', 'twisted into an unkempt chignon' => 'messy_chignon', 'worn in a minimalistic style' => 'minimal_styling',
      'arranged into a series of spikes' => 'multiple_spikes', 'pulled into a multi stranded set of braids' => 'multistrand_braids', 'with twin curls framing their face' => 'paired_face_curls',
      'made puffy by an overly ample amount of frizz' => 'puffy_frizz', 'made puffy by overly ample amounts of frizz' => 'puffy_frizz',
      'arranged in overlapping braids that form a ridged spiral from crown to brow' => 'raised_spiral_braids_from_crown_to_brow', 'cropped short on the right side' => 'right_crop',
      'twisted into a series of tight knots along the scalp' => 'scalp_knots', 'that wraps around their face in a severe pixie cut' => 'severe_pixie',
      'adorned with intricate tribal patterns shaved into the sides' => 'shaved_side_motifs', 'corded in thick, tight coils layered in a shell like pattern over their scalp' => 'shell_pattern_of_tight_scalp_coils',
      'cut short at the temples' => 'short_temples', 'with a single braid trailing down the back' => 'single_back_braid', 'cut at a sharp slant' => 'slanted_cut',
      'gathered into multiple small braids tied with leather cords' => 'small_leather_bound_braids', 'with short, spiky tufts at the crown' => 'spiky_crown_tufts',
      'sectioned into a handful of spiraled knots' => 'spiral_knots', 'piled on top of their head in an complicated network of spirals' => 'spiral_updo',
      'cut to hang down their back in a steeply sloped v shape' => 'steep_v_back', "with a prominent widow's peak" => 'strong_widows_peak', "with a subtle widow's peak" => 'subtle_widows_peak',
      'twisted into a nest of unruly, tangled locks' => 'tangled_locks', 'marked with three distinct shaved stripes that run down the center of their head' => 'three_shaved_center_stripes',
      'wound into a tight, spartan chignon' => 'tight_chignon', 'severely pulled back into a high set ponytail' => 'tight_high_ponytail',
      'twisted into a tight roll at the nape of their neck' => 'tight_nape_roll', 'shaved into a tight undercut' => 'tight_undercut', 'twisted into uneven salt locks' => 'uneven_salt_locks',
      'tangled in wild, uneven tufts' => 'uneven_tangled_tufts', 'tumbling down into a wild mass of curls' => 'wild_cascading_curls', 'parted in a zig zagging line' => 'zigzag_part'
    }.transform_values { |k| "q_#{k}" }.freeze
    OWN_QUIRKS = [
      [/mohawk/, 'q_central_spiked_ridge'], [/\bbuns\b/, 'q_spiral_knots'], [/two ponytails|twin ponytails|pair of [^.]*ponytails/, 'q_twin_ponytails'], [/pigtail/, 'q_pigtails'],
      [/half ponytail/, 'q_half_ponytail'], [/high[^.]*ponytail/, 'q_tight_high_ponytail'], [/ponytail|horsetail/, 'q_ponytail'],
      [/(?:mess|loose|unkempt|dishevel)[^.]*(?:\bbun\b|chignon)/, 'q_messy_chignon'], [/tight[^.]*chignon/, 'q_tight_chignon'], [/chignon/, 'q_chignon'], [/roll (?:held )?at the nape/, 'q_tight_nape_roll'],
      [/\bbun\b|topknot/, 'q_bun'], [/(?:braid|plait|woven|wound|coiled)[^.]*(?:coronet|around their head|like a crown)/, 'q_loose_woven_crown'],
      [/held aloft|swept up|pinned up|piled|updo|upon the crown/, 'q_loose_corkscrew_updo'], [/(?:shell|bead)[^.]*braids/, 'q_full_shell_beaded_braids'],
      [/(?:tiny|many|thin|multiple|multitude|myriad)[^.]*braids/, 'q_fine_braids_throughout'], [/braids at the temples/, 'q_fine_temple_braids'], [/dreadlock|ropy|ropey|\blocs\b/, 'q_coarse_rope_locks'],
      [/braids/, 'q_elaborate_braids'], [/\bbraid\b|\bqueue\b|\bplait\b|(?:worn|tightly) braided/, 'q_single_braid'], [/undercut|(?:shaved|trimmed|cropped)[^.]*\bsides\b/, 'q_tight_undercut'],
      [/spik(?:e|y)/, 'q_multiple_spikes'], [/side swept|over one eye/, 'q_thick_side_bangs'], [/bangs|\bfringe\b/, 'q_feathered_long_bangs'], [/pixie/, 'q_sheared_pixie'],
      [/v shape/, 'q_steep_v_back'], [/widow's peak/, 'q_strong_widows_peak'], [/corkscrew|ringlet|\bcoils/, 't_ringleted'], [/\bcurls/, 'q_loose_curls'], [/\bwaves/, 'q_wild_waves'],
      [/lank clumps|matted/, 't_matted'], [/disarray|wild|tangles\b|shaggy mess|rumpled/, 'q_wild_tangles'], [/tied back/, 't_tied_back'],
      [/(?:swept|pulled|drawn|brushed|smoothed|held|pinned|slicked) back/, 'q_swept_back_temples']
    ].freeze
    # Too little to see to give up a texture for.
    SLIGHT = %w[q_minimal_styling q_subtle_back_layers].freeze
    BANGS = %w[q_feathered_long_bangs q_long_fringe q_thick_side_bangs q_short_upswept_bangs q_asymmetric_bangs q_jagged_bangs q_curled_asymmetric_bangs].freeze
    # Put up or tied close: these keep their size however long the hair is.
    UP = %w[q_bun q_chignon q_messy_chignon q_tight_chignon q_tight_nape_roll q_loose_corkscrew_updo q_corkscrew_pile q_spiral_updo q_spiral_knots q_flat_silk_wrapped_coils q_braid_web
            q_scalp_knots q_close_rows_with_nape_knots q_curved_symmetrical_rows q_raised_spiral_braids_from_crown_to_brow q_shell_pattern_of_tight_scalp_coils q_crown_tangles q_knotted_mat
            q_shoulder_length_banana_curls q_soft_shoulder_waves t_upswept].freeze

    # Words that color a part of the hair => [picture of the part, its color]. A number is the
    # hair's own color made lighter (above 0) or darker; COLOR takes the color word found in the text.
    GREY = [158, 158, 160].freeze
    SILVER = [206, 210, 216].freeze
    WHITE = [246, 246, 242].freeze
    BLACK = [30, 27, 28].freeze
    COPPER = [196, 100, 48].freeze
    GOLD = [236, 188, 74].freeze
    COLORED = [
      [/blonde highlighted braids/, 'q_blonde_highlighted_binding_braids', [232, 204, 130]], [/copper touched braids/, 'q_copper_binding_braids', COPPER],
      [/gold sheened/, 'q_gold_sheen_curtain', GOLD], [/bands of black/, 'q_black_bands', BLACK],
      [/copper highlights/, 'q_copper_highlights', COPPER], [/pale blonde highlights/, 'q_pale_blonde_highlights', [240, 226, 180]], [/sun bleached highlights/, 'q_sun_bleached_highlights', [240, 222, 172]],
      [/striated highlights/, 'q_striped_highlights', 0.45], [/highlights?\b|highlighting/, 'q_copper_highlights', :color, 0.45],
      [/streaked with gold/, 'q_gold_streaks', GOLD], [/streaked with silvery grey/, 'q_silvery_grey_streaks', [186, 188, 194]], [/streaked with silver/, 'q_silver_streaks', SILVER],
      [/streaked with grey/, 'q_grey_streaks', GREY], [/bright white streaks/, 'q_bright_white_streaks', [252, 252, 250]], [/streaked with white/, 'q_white_streaks', WHITE],
      [/dark ebon streaks/, 'q_ebon_streaks', BLACK], [/lighter streaks/, 'q_lighter_streaks', 0.45], [/silver streaks running down each side/, 'q_paired_silver_side_streaks', SILVER],
      [/black streak\b/, 'q_black_streak', BLACK], [/blue streak\b/, 'q_blue_streak', [58, 104, 200]], [/grey streak\b/, 'q_grey_streak', GREY], [/reddish streak\b/, 'q_reddish_streak', [176, 78, 50]],
      [/red streak\b/, 'q_red_streak', [190, 40, 32]], [/silver streak\b/, 'q_silver_streak', SILVER], [/white streak\b/, 'q_white_streak', WHITE], [/streak\b/, 'q_white_streak', :color, WHITE],
      [/streak(?:s|ed)\b|strands of|riddled with/, 'q_silver_streaks', :color, 0.45],
      [/grey at the temples/, 'q_grey_temples', GREY], [/silver at the temples/, 'q_silver_temples', SILVER], [/white at the temples/, 'q_white_temples', WHITE],
      [/grey tufts|tufts of grey/, 'q_grey_ear_tufts', GREY], [/silver tufts|tufts of silver/, 'q_silver_ear_tufts', SILVER], [/white tufts|tufts of white/, 'q_white_ear_tufts', WHITE],
      [/ashen lowlights/, 'q_ash_lowlights', [96, 94, 92]], [/lowlights/, 'q_tonal_lowlights', -0.45], [/greying at the roots/, 'q_grey_roots', GREY], [/indigo tones at the ends/, 'q_indigo_gradient_tips', [74, 60, 170]],
      [/lighter hue near the tips/, 'q_lightened_ends', 0.5], [/scarlet tips/, 'q_scarlet_tips', [206, 30, 34]], [/white blonde tips/, 'q_white_blonde_tips', [246, 238, 208]],
      [/crimson tipped/, 't_crimson_tipped', [176, 24, 36]], [/\btips\b|\btipped (?:curls|hair|locks|ends)\b/, 'q_white_blonde_tips', :color, 0.5],
      [/silver and grey$|peppered with/, 'q_silver_and_grey_flecks', [190, 192, 196]],
      [/blonde highlighted/, 't_blonde_highlighted', [232, 204, 130]], [/copper tinged/, 't_copper_tinged', COPPER], [/ebon striped/, 't_ebon_striped', BLACK], [/peppered/, 't_peppered', [190, 192, 196]],
      [/sun bleached/, 't_sun_bleached', [240, 222, 172]], [/sun tinted/, 't_sun_tinted', [232, 190, 110]]
    ].freeze
    # Those that can stand before the word hair, with the color.
    IN_FRONT = [*COLORED.select { |_, k, *| k.start_with?('t_') }, [/\btipped\b/, 'q_white_blonde_tips', :color, 0.5]].freeze
    # Parts at the ends of the hair, wherever those are; parts that are locks of their own.
    TIPS = %w[q_white_blonde_tips q_indigo_gradient_tips q_lightened_ends q_scarlet_tips t_crimson_tipped].freeze
    # Parts drawn on short hair => the ones that show on long hair in their place.
    LONG_PART = { 'q_ebon_streaks' => 'q_bright_white_streaks', 'q_lighter_streaks' => 'q_silver_streaks', 'q_blue_streak' => 'q_red_streak',
                  't_blonde_highlighted' => 'q_pale_blonde_highlights', 't_peppered' => 'q_silver_and_grey_flecks' }.freeze
    SUBTLE = %w[q_gold_sheen_curtain].freeze
    TUFTS = %w[q_grey_ear_tufts q_silver_ear_tufts q_white_ear_tufts].freeze
    # Colored parts whose words also name the shape.
    WITH_SHAPE = %w[q_blonde_highlighted_binding_braids q_copper_binding_braids q_gold_sheen_curtain q_black_bands].freeze
    COLOR_TEXTURES = %w[t_blonde_highlighted t_copper_tinged t_crimson_tipped t_ebon_striped t_peppered t_sun_bleached t_sun_tinted].freeze

    def named(table, text)
      table.keys.select { |k| text.match?(/(?<![a-z'])#{Regexp.escape(k)}(?![a-z'])/) }.max_by(&:size)&.then { |k| table[k] }
    end

    def own(table, text) = table.find { |rx, _| text.match?(rx) }&.last

    # @param before what stands before the word hair, after: what follows it
    # @param size the pictures' own lengths, in head widths { key => 2.4 }
    # @return [Hash] :hair the picture, :length (LENGTHS), :parts [[picture, color], ...], :tufts true for long
    #   ones behind the ears, :under the picture behind bangs
    def read(before, after, size)
      front = plain(before)
      back = plain(after)
      quirk = QUIRKS.sort_by { |k, _| -k.size }.find { |k, _| back.include?(k) }&.last
      parts = [part(front, IN_FRONT), part(back, COLORED - IN_FRONT)].compact
      tufts = quirk == 'q_long_ear_tufts'
      quirk = nil if tufts
      shape = parts.map(&:first).find { |k| WITH_SHAPE.include?(k) }
      quirk ||= shape || (own(OWN_QUIRKS, back[/\A.*?(?=\b(?:beneath|under|underneath)\b|\z)/]) unless tufts)
      cut, length = named(CUTS, front) || own(OWN_CUTS, front) || (own(OWN_CUTS, back) unless quirk) || [nil, nil]
      rest = cut ? front.sub(cut.delete_prefix('c_').tr('_', ' '), '') : front
      texture = named(TEXTURES, rest) || own(OWN_TEXTURES, rest)
      texture = nil if COLOR_TEXTURES.include?(texture)
      hair = choose(cut, length, texture, quirk, parts.map(&:first), size)
      # Bangs on long hair: the hair, and the bangs over it.
      under = choose(cut, length, texture, nil, [], size) if BANGS.include?(hair) && LENGTHS[length] && LENGTHS[length][0] >= 1.8
      { hair: hair, under: under, length: length, parts: (parts.uniq(&:first) unless parts.empty?), tufts: (true if tufts) }.compact
    end

    # The colored part a text tells of: [picture, color or how much lighter]
    def part(text, table)
      _, key, color, other = table.find { |rx, *| text.match?(rx) }
      return unless key

      if color == :color
        words = text[/(?:streaked|riddled|strands|streaks?|hints?|laced|threaded) (?:with|of) .*/] || text[/[a-z' ]+(?=(?: tipped| tips| streaks?| highlights?)\b)/]
        color = Looks.hair_color(words.to_s) || other
      end
      [key, color]
    end

    def choose(cut, length, texture, quirk, parts, size)
      return cut if BARE.include?(cut) && !%w[q_large_bald_spot q_bald_crown_with_perimeter_fringe].include?(quirk)

      want = LENGTHS[length]&.first
      quirk = nil if SLIGHT.include?(quirk) && texture
      if quirk
        return 'q_all_direction_tufts' if quirk == 'q_wild_tangles' && want && want < 1.4

        return quirk.start_with?('t_') ? textured(cut, want, quirk, size) : quirk
      end
      return cut if texture && SHAPED.include?(cut)
      return textured(cut, want, texture, size) if texture

      # The colored part's own picture, where its hair is about as long.
      base = parts.find { |k| !WITH_SHAPE.include?(k) && size[k] }
      return base if base && (!want || (Math.log(size[base] / want).abs < 0.32 && !SHAPED.include?(cut)))

      cut || 'c_short'
    end

    def textured(cut, want, texture, size)
      return texture unless want

      texture = ON_LONG[texture] if want >= 2.0 && ON_LONG.key?(texture)
      return cut unless texture

      long = size.fetch(texture, 1.5)
      # Longer than its picture can be made: the longest one like it.
      if !PLAITS.include?(texture) && want > CHIN + ((long - CHIN) * STRETCH.end) + 0.5
        [CURLS, WAVES, ROUGH].any? { |ks| ks.include?(texture) } ? (want > 4 ? 'c_hip_sweeping' : 'c_long') : cut
      elsif want < 1.45 && long > 1.7 then ON_SHORT[texture] ? ON_SHORT[texture][want < 1.3 ? 0 : 1] : cut
      else
        texture
      end
    end
  end
end
