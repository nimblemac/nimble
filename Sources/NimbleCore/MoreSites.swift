/// Hundreds more websites: the names people say, the address, and the search page when there is one. Every address was checked.
extension Site {
    static let more: [Site] = list.split(separator: "\n").map { line in
        let parts = line.split(separator: "|").map(String.init)
        return Site(names: parts[0].split(separator: ",").map(String.init), home: parts[1], search: parts.count > 2 ? parts[2] : nil)
    }

    private static let list = """
    bank of america|https://www.bankofamerica.com
    chase|https://www.chase.com
    chase bank|https://www.chase.com
    wells fargo|https://www.wellsfargo.com
    capital one|https://www.capitalone.com
    citibank,citi bank|https://www.citi.com
    american express,amex|https://www.americanexpress.com
    discover card|https://www.discover.com
    us bank|https://www.usbank.com
    pnc bank,pnc|https://www.pnc.com
    td bank|https://www.td.com
    navy federal|https://www.navyfederal.org
    ally bank|https://www.ally.com
    sofi|https://www.sofi.com
    chime|https://www.chime.com
    venmo|https://venmo.com
    cash app|https://cash.app
    zelle|https://www.zellepay.com
    wise,transferwise|https://wise.com
    revolut|https://www.revolut.com
    klarna|https://www.klarna.com
    fidelity|https://www.fidelity.com
    charles schwab,schwab|https://www.schwab.com
    vanguard|https://investor.vanguard.com
    robinhood|https://robinhood.com
    etrade,e trade|https://us.etrade.com
    coinbase,coin base|https://www.coinbase.com
    yahoo finance|https://finance.yahoo.com
    turbotax,turbo tax|https://turbotax.intuit.com
    credit karma|https://www.creditkarma.com
    irs|https://www.irs.gov
    social security administration|https://www.ssa.gov
    medicare|https://www.medicare.gov
    usa gov|https://www.usa.gov
    nasa|https://www.nasa.gov
    dhl|https://www.dhl.com
    united airlines|https://www.united.com
    delta airlines,delta air lines|https://www.delta.com
    american airlines|https://www.aa.com
    southwest airlines|https://www.southwest.com
    jetblue,jet blue|https://www.jetblue.com
    alaska airlines|https://www.alaskaair.com
    frontier airlines|https://www.flyfrontier.com
    british airways|https://www.britishairways.com
    lufthansa|https://www.lufthansa.com
    ryanair,ryan air|https://www.ryanair.com
    easyjet,easy jet|https://www.easyjet.com
    norwegian air|https://www.norwegian.com
    sas airlines|https://www.flysas.com
    emirates|https://www.emirates.com
    amtrak|https://www.amtrak.com
    greyhound|https://www.greyhound.com
    flixbus|https://www.flixbus.com
    lyft|https://www.lyft.com
    turo|https://turo.com
    enterprise rent a car|https://www.enterprise.com
    hertz|https://www.hertz.com
    marriott|https://www.marriott.com
    hilton|https://www.hilton.com
    hyatt|https://www.hyatt.com
    vrbo|https://www.vrbo.com
    trivago|https://www.trivago.com
    agoda|https://www.agoda.com
    priceline|https://www.priceline.com
    hostelworld|https://www.hostelworld.com
    waze|https://www.waze.com
    apple maps|https://maps.apple.com
    grubhub,grub hub|https://www.grubhub.com
    dominos,domino's|https://www.dominos.com
    pizza hut|https://www.pizzahut.com
    mcdonalds,mcdonald's|https://www.mcdonalds.com
    starbucks|https://www.starbucks.com
    chipotle|https://www.chipotle.com
    subway|https://www.subway.com
    taco bell|https://www.tacobell.com
    burger king|https://www.bk.com
    kfc|https://www.kfc.com
    chick fil a|https://www.chick-fil-a.com
    resy|https://resy.com
    allrecipes,all recipes|https://www.allrecipes.com|/search?q={}
    food network|https://www.foodnetwork.com
    bon appetit|https://www.bonappetit.com
    serious eats|https://www.seriouseats.com
    hellofresh,hello fresh|https://www.hellofresh.com
    kroger|https://www.kroger.com
    whole foods|https://www.wholefoodsmarket.com
    trader joes,trader joe's|https://www.traderjoes.com
    aldi|https://www.aldi.us
    lowes,lowe's|https://www.lowes.com|/search?searchTerm={}
    wayfair|https://www.wayfair.com|/keyword.php?keyword={}
    macys,macy's|https://www.macys.com
    nordstrom|https://www.nordstrom.com
    kohls,kohl's|https://www.kohls.com
    tj maxx|https://tjmaxx.tjx.com
    sephora|https://www.sephora.com
    ulta|https://www.ulta.com
    cvs|https://www.cvs.com
    walgreens|https://www.walgreens.com
    rite aid|https://www.riteaid.com
    gamestop,game stop|https://www.gamestop.com
    newegg,new egg|https://www.newegg.com|/p/pl?d={}
    b and h photo,b&h photo|https://www.bhphotovideo.com
    micro center|https://www.microcenter.com
    nike|https://www.nike.com|/w?q={}
    adidas|https://www.adidas.com
    puma|https://us.puma.com
    under armour|https://www.underarmour.com
    lululemon|https://shop.lululemon.com
    zara|https://www.zara.com
    h and m,h&m|https://www.hm.com
    uniqlo|https://www.uniqlo.com
    gap clothing|https://www.gap.com
    old navy|https://oldnavy.gap.com
    asos|https://www.asos.com
    foot locker|https://www.footlocker.com
    stockx,stock x|https://stockx.com
    poshmark|https://poshmark.com
    depop|https://www.depop.com
    vinted|https://www.vinted.com
    craigslist,craigs list|https://www.craigslist.org
    offerup,offer up|https://offerup.com
    petco|https://www.petco.com
    petsmart|https://www.petsmart.com
    chewy|https://www.chewy.com
    autozone|https://www.autozone.com
    carvana|https://www.carvana.com
    carmax|https://www.carmax.com
    cars.com|https://www.cars.com
    tesla|https://www.tesla.com
    kelley blue book|https://www.kbb.com
    samsung|https://www.samsung.com
    sony|https://www.sony.com
    dell|https://www.dell.com
    hp|https://www.hp.com
    lenovo|https://www.lenovo.com
    logitech|https://www.logitech.com
    nvidia|https://www.nvidia.com
    microsoft|https://www.microsoft.com
    verizon|https://www.verizon.com
    at and t,at&t|https://www.att.com
    t mobile,t-mobile|https://www.t-mobile.com
    xfinity|https://www.xfinity.com
    comcast|https://www.xfinity.com
    spectrum internet|https://www.spectrum.com
    realtor.com,realtor dot com|https://www.realtor.com
    redfin|https://www.redfin.com
    trulia|https://www.trulia.com
    apartments.com,apartments dot com|https://www.apartments.com
    amazon music|https://music.amazon.com
    audible|https://www.audible.com|/search?keywords={}
    kindle|https://read.amazon.com
    pandora|https://www.pandora.com
    tidal|https://tidal.com
    deezer|https://www.deezer.com
    sirius xm|https://www.siriusxm.com
    bandcamp,band camp|https://bandcamp.com|/search?q={}
    genius lyrics,genius|https://genius.com|/search?q={}
    shazam|https://www.shazam.com
    billboard|https://www.billboard.com
    iheart radio,iheartradio|https://www.iheart.com
    apple tv|https://tv.apple.com
    apple podcasts|https://podcasts.apple.com
    espn plus|https://plus.espn.com
    fubo|https://www.fubo.tv
    sling tv|https://www.sling.com
    youtube tv|https://tv.youtube.com
    youtube kids|https://www.youtubekids.com
    tubi|https://tubitv.com
    pluto tv|https://pluto.tv
    roku|https://www.roku.com
    plex|https://app.plex.tv
    dailymotion|https://www.dailymotion.com
    ted talks|https://www.ted.com|/search?q={}
    kick|https://kick.com
    fox news|https://www.foxnews.com
    msnbc|https://www.ms.now
    nbc news|https://www.nbcnews.com
    abc news|https://abcnews.go.com
    cbs news|https://www.cbsnews.com
    npr|https://www.npr.org
    washington post|https://www.washingtonpost.com
    wall street journal,wsj|https://www.wsj.com
    usa today|https://www.usatoday.com
    la times,los angeles times|https://www.latimes.com
    the guardian,guardian|https://www.theguardian.com
    reuters|https://www.reuters.com
    associated press,ap news|https://apnews.com
    bloomberg|https://www.bloomberg.com
    forbes|https://www.forbes.com
    business insider|https://www.businessinsider.com
    cnbc|https://www.cnbc.com
    financial times|https://www.ft.com
    the economist,economist|https://www.economist.com
    time magazine|https://time.com
    politico|https://www.politico.com
    axios|https://www.axios.com
    al jazeera|https://www.aljazeera.com
    daily mail|https://www.dailymail.co.uk
    huffpost,huffington post|https://www.huffpost.com
    buzzfeed,buzz feed|https://www.buzzfeed.com
    vice|https://www.vice.com
    the atlantic|https://www.theatlantic.com
    new yorker|https://www.newyorker.com
    national geographic,nat geo|https://www.nationalgeographic.com
    the verge|https://www.theverge.com
    techcrunch,tech crunch|https://techcrunch.com
    wired|https://www.wired.com
    ars technica|https://arstechnica.com
    engadget|https://www.engadget.com
    cnet|https://www.cnet.com
    mashable|https://mashable.com
    gizmodo|https://gizmodo.com
    9to5mac,9 to 5 mac,nine to five mac|https://9to5mac.com
    macrumors,mac rumors|https://www.macrumors.com
    hacker news|https://news.ycombinator.com
    product hunt|https://www.producthunt.com
    y combinator|https://www.ycombinator.com
    ign|https://www.ign.com
    polygon|https://www.polygon.com
    kotaku|https://kotaku.com
    bleacher report|https://bleacherreport.com
    nfl|https://www.nfl.com
    nba|https://www.nba.com
    mlb|https://www.mlb.com
    nhl|https://www.nhl.com
    fifa|https://www.fifa.com
    uefa|https://www.uefa.com
    premier league|https://www.premierleague.com
    formula one,formula 1,f1|https://www.formula1.com
    ufc|https://www.ufc.com
    yahoo sports|https://sports.yahoo.com
    strava|https://www.strava.com
    myfitnesspal,my fitness pal|https://www.myfitnesspal.com
    peloton|https://www.onepeloton.com
    garmin connect|https://connect.garmin.com
    headspace|https://www.headspace.com
    calm|https://www.calm.com
    webmd,web md|https://www.webmd.com
    mayo clinic|https://www.mayoclinic.org
    healthline|https://www.healthline.com
    mychart,my chart|https://www.mychart.org
    zocdoc|https://www.zocdoc.com
    accuweather|https://www.accuweather.com
    wunderground,weather underground|https://www.wunderground.com
    national weather service|https://www.weather.gov
    google play|https://play.google.com|/store/search?q={}
    google earth|https://earth.google.com/web
    google trends|https://trends.google.com
    google ads|https://ads.google.com
    google cloud|https://console.cloud.google.com
    google books|https://books.google.com
    google shopping|https://shopping.google.com
    google tasks|https://tasks.google.com
    google chat|https://chat.google.com
    google voice|https://voice.google.com
    google account|https://myaccount.google.com
    google password manager|https://passwords.google.com
    google admin|https://admin.google.com
    google tag manager|https://tagmanager.google.com
    google colab,colab|https://colab.research.google.com
    google ai studio,ai studio|https://aistudio.google.com
    notebook lm,notebooklm|https://notebooklm.google.com
    looker studio|https://lookerstudio.google.com
    google my business,google business profile|https://business.google.com
    google one|https://one.google.com
    google domains|https://domains.google
    blogger|https://www.blogger.com
    google arts and culture|https://artsandculture.google.com
    google fonts|https://fonts.google.com
    icloud mail|https://www.icloud.com/mail
    app store connect|https://appstoreconnect.apple.com
    apple developer|https://developer.apple.com
    apple support|https://support.apple.com
    apple id|https://account.apple.com
    microsoft word online,word online,word,microsoft word|https://word.cloud.microsoft
    excel online,excel,microsoft excel|https://excel.cloud.microsoft
    powerpoint online,powerpoint,microsoft powerpoint|https://powerpoint.cloud.microsoft
    sharepoint,share point|https://www.office.com/launch/sharepoint
    azure|https://portal.azure.com
    aol|https://www.aol.com
    aol mail|https://mail.aol.com
    zoho|https://www.zoho.com
    fastmail|https://www.fastmail.com
    superhuman|https://mail.superhuman.com
    webex|https://www.webex.com
    loom|https://www.loom.com
    basecamp|https://basecamp.com
    linear app|https://linear.app
    confluence|https://www.atlassian.com/software/confluence
    bitbucket|https://bitbucket.org
    todoist|https://app.todoist.com
    evernote|https://www.evernote.com
    ticktick|https://ticktick.com
    wetransfer,we transfer|https://wetransfer.com
    box.com|https://www.box.com
    lastpass,last pass|https://www.lastpass.com
    one password,1password|https://my.1password.com
    bitwarden|https://vault.bitwarden.com
    dashlane|https://www.dashlane.com
    typeform|https://www.typeform.com
    surveymonkey,survey monkey|https://www.surveymonkey.com
    zapier|https://zapier.com
    make.com|https://www.make.com
    ifttt|https://ifttt.com
    zendesk|https://www.zendesk.com
    intercom|https://www.intercom.com
    freshbooks|https://www.freshbooks.com
    xero|https://www.xero.com
    gusto|https://gusto.com
    adp|https://www.adp.com
    workday|https://www.workday.com
    pipedrive|https://www.pipedrive.com
    buffer|https://buffer.com
    hootsuite|https://www.hootsuite.com
    later.com|https://later.com
    klaviyo|https://www.klaviyo.com
    convertkit|https://kit.com
    beehiiv|https://www.beehiiv.com
    patreon|https://www.patreon.com
    ko-fi,kofi|https://ko-fi.com
    gumroad|https://gumroad.com
    kickstarter|https://www.kickstarter.com
    gofundme,go fund me|https://www.gofundme.com
    indiegogo|https://www.indiegogo.com
    cloudflare,cloud flare|https://dash.cloudflare.com
    vercel|https://vercel.com
    netlify|https://www.netlify.com
    supabase|https://supabase.com/dashboard
    firebase|https://console.firebase.google.com
    aws,amazon web services|https://console.aws.amazon.com
    digitalocean,digital ocean|https://cloud.digitalocean.com
    heroku|https://dashboard.heroku.com
    godaddy,go daddy|https://www.godaddy.com
    namecheap|https://www.namecheap.com
    replit|https://replit.com
    codepen,code pen|https://codepen.io
    npm|https://www.npmjs.com|/search?q={}
    docker hub|https://hub.docker.com
    hugging face,huggingface|https://huggingface.co
    openai|https://openai.com
    anthropic|https://www.anthropic.com
    midjourney|https://www.midjourney.com
    elevenlabs,eleven labs|https://elevenlabs.io
    runway|https://runwayml.com
    suno|https://suno.com
    deepl,deep l|https://www.deepl.com/translator
    deepseek,deep seek|https://chat.deepseek.com
    mistral|https://chat.mistral.ai
    poe|https://poe.com
    character ai|https://character.ai
    lovable|https://lovable.dev
    behance|https://www.behance.net|/search/projects?search={}
    dribbble,dribble|https://dribbble.com|/search/{}
    unsplash|https://unsplash.com|/s/photos/{}
    pexels|https://www.pexels.com|/search/{}/
    pixabay|https://pixabay.com
    shutterstock|https://www.shutterstock.com
    getty images|https://www.gettyimages.com
    freepik|https://www.freepik.com
    flickr|https://www.flickr.com
    deviantart,deviant art|https://www.deviantart.com
    artstation|https://www.artstation.com
    tumblr|https://www.tumblr.com
    imgur|https://imgur.com
    giphy|https://giphy.com|/search/{}
    nextdoor,next door|https://nextdoor.com
    meetup,meet up|https://www.meetup.com
    eventbrite,event brite|https://www.eventbrite.com
    stubhub,stub hub|https://www.stubhub.com
    seatgeek,seat geek|https://seatgeek.com
    fandango|https://www.fandango.com
    letterboxd|https://letterboxd.com|/search/{}/
    amc theatres,amc theaters|https://www.amctheatres.com
    tinder|https://tinder.com
    bumble|https://bumble.com
    hinge|https://hinge.co
    match.com|https://www.match.com
    mastodon|https://mastodon.social
    be real,bereal|https://bereal.com
    signal|https://signal.org
    wechat|https://www.wechat.com
    viber|https://www.viber.com
    edx|https://www.edx.org
    skillshare|https://www.skillshare.com
    masterclass,master class|https://www.masterclass.com
    codecademy,code academy|https://www.codecademy.com
    brilliant|https://brilliant.org
    chegg|https://www.chegg.com
    canvas lms|https://www.instructure.com
    blackboard|https://www.blackboard.com
    kahoot|https://kahoot.com
    wolfram alpha|https://www.wolframalpha.com|/input?i={}
    desmos|https://www.desmos.com/calculator
    merriam webster,webster dictionary|https://www.merriam-webster.com|/dictionary/{}
    dictionary.com|https://www.dictionary.com
    thesaurus.com,thesaurus|https://www.thesaurus.com
    britannica|https://www.britannica.com
    wikihow,wiki how|https://www.wikihow.com
    internet archive,archive.org|https://archive.org
    project gutenberg|https://www.gutenberg.org
    ancestry|https://www.ancestry.com
    ziprecruiter,zip recruiter|https://www.ziprecruiter.com
    monster jobs|https://www.monster.com
    wellfound|https://wellfound.com
    toptal|https://www.toptal.com
    99designs|https://99designs.com
    angi,angie's list|https://www.angi.com
    thumbtack|https://www.thumbtack.com
    taskrabbit,task rabbit|https://www.taskrabbit.com
    legalzoom,legal zoom|https://www.legalzoom.com
    minecraft|https://www.minecraft.net
    fortnite|https://www.fortnite.com
    epic games|https://store.epicgames.com
    playstation|https://www.playstation.com
    xbox|https://www.xbox.com
    nintendo|https://www.nintendo.com
    ea sports|https://www.ea.com
    blizzard|https://www.blizzard.com
    lichess|https://lichess.org
    coolmath games,cool math games|https://www.coolmathgames.com
    poki|https://poki.com
    wordle|https://www.nytimes.com/games/wordle/index.html
    nyt games,new york times games|https://www.nytimes.com/crosswords
    nyt connections|https://www.nytimes.com/games/connections
    speedtest,speed test|https://www.speedtest.net
    fast.com|https://fast.com
    down detector,downdetector|https://downdetector.com
    virustotal|https://www.virustotal.com
    have i been pwned|https://haveibeenpwned.com
    i love pdf,ilovepdf|https://www.ilovepdf.com
    small pdf,smallpdf|https://smallpdf.com
    cloudconvert|https://cloudconvert.com
    tinypng|https://tinypng.com
    bitly|https://bitly.com
    xe currency|https://www.xe.com
    timeanddate|https://www.timeanddate.com
    similarweb|https://www.similarweb.com
    ahrefs|https://ahrefs.com
    semrush|https://www.semrush.com
    bing webmaster tools|https://www.bing.com/webmasters
    meta business suite,business suite|https://business.facebook.com
    facebook ads manager,ads manager|https://adsmanager.facebook.com
    tiktok studio|https://www.tiktok.com/tiktokstudio
    instagram reels|https://www.instagram.com/reels/
    amazon seller central,seller central|https://sellercentral.amazon.com
    nimble|https://nimblemac.com
    svt play|https://www.svtplay.se
    tv4 play|https://www.tv4play.se
    aftonbladet|https://www.aftonbladet.se
    expressen|https://www.expressen.se
    blocket|https://www.blocket.se
    hemnet|https://www.hemnet.se
    swish|https://www.swish.nu
    swedbank|https://www.swedbank.se
    nordea|https://www.nordea.com
    handelsbanken|https://www.handelsbanken.se
    bbc iplayer|https://www.bbc.co.uk/iplayer
    bbc news|https://www.bbc.com/news
    sky news|https://news.sky.com
    argos|https://www.argos.co.uk
    tesco|https://www.tesco.com
    john lewis|https://www.johnlewis.com
    deliveroo|https://deliveroo.co.uk
    just eat|https://www.just-eat.co.uk
    """
}
