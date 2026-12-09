function fig = qkd_gui(protokoll)
% QKD_GUI  Grafikus felület a BB84 (bb84.m) és a BBM92 (bbm92.m) szimulációhoz
%
%   qkd_gui              megnyitja a felületet, a BB84 van kiválasztva
%   qkd_gui('BBM92')     ugyanez, a BBM92 van kiválasztva
%   fig = qkd_gui(...);  ugyanez, és visszaadja az ablakot (uifigure)
%
% Bal oldalt fent a protokoll választója (BB84 / BBM92), alatta a kiválasztott
% protokoll paraméterei. A "Szimuláció indítása" gomb a megadott paraméterekkel
% lefuttatja a protokoll szkriptjét (bb84.m vagy bbm92.m); jobb oldalt megjelenik az
% eredménytáblázat és a szkript kiírása. A két protokoll mezői és utolsó eredménye
% külön megmarad, a váltás nem törli őket.
%
% A felület az alapértékeket a szkriptből olvassa ki: minden paraméternél az első
% "név = érték;" sort keresi meg (az érték lehet több soros mátrix is: [a, b; c, d]).
% Indításkor a szkript szövegében ugyanezekben a sorokban kicseréli az értéket a
% mezőben megadottra, és ezt a másolatot futtatja le. A másolat ideiglenes fájl a
% szkript mellett; a futás után törlődik. A szkriptekhez így nem kell semmit
% hozzáírni: a clear, a származtatott mennyiségek (dt, N_total, ...) ugyanolyanok,
% mint önálló futtatáskor.
%
% Az ablak programból készül (uifigure + uigridlayout).

if nargin < 1, protokoll = 'BB84'; end
prot  = protokollok(fileparts(mfilename('fullpath')));
aktiv = find(strcmpi({prot.nev}, protokoll), 1);
if isempty(aktiv)
    error('qkd_gui:protokoll', 'Ismeretlen protokoll: %s (BB84 vagy BBM92 lehet).', protokoll);
end
for ip = 1:numel(prot)
    prot(ip).alap = alapertekek(prot(ip).fajl, prot(ip).P(:,1));
end

kepernyo = get(groot, 'ScreenSize');                 % [1 1 szélesség magasság]
magassag = max(700, min(1010, kepernyo(4) - 90));    % amennyi kifér, legfeljebb 1010 (a bal oldal görgethető)
fig = uifigure('Name', 'QKD szimuláció (BB84 / BBM92)', 'Position', [60 40 1350 magassag]);
fo  = uigridlayout(fig, [1 2], 'ColumnWidth', {520, '1x'});   % bal oldal: felirat (név) + mezők

%% Bal oldal: protokollválasztó, a protokollok paraméterei, várható értékek
% Sorok: 1 választó | protokollonként egy tároló (csak a kiválasztott látszik) | várható értékek
n_p = numel(prot);
bal = uigridlayout(fo, [n_p + 2, 1], 'RowHeight', sor_magassagok(n_p, aktiv), 'RowSpacing', 4, ...
    'Scrollable', 'on', 'Padding', [0 0 4 0]);

valaszto = uibuttongroup(bal, 'Title', 'Protokoll', 'FontWeight', 'bold', ...
    'SelectionChangedFcn', @(~, ev) protokoll_valt(fig, ev.NewValue.UserData));
for ip = 1:n_p
    uiradiobutton(valaszto, 'Text', prot(ip).leiras, 'UserData', ip, ...
        'Position', [10 + 245*(ip - 1), 5, 240, 22], 'Value', ip == aktiv);
end

for ip = 1:n_p
    kont = uipanel(bal, 'BorderType', 'none', 'Visible', ip == aktiv);
    n_c  = numel(prot(ip).cimek);
    kg   = uigridlayout(kont, [n_c 1], 'RowHeight', repmat({'fit'}, 1, n_c), 'RowSpacing', 4, ...
        'Padding', [0 0 0 0]);
    prot(ip).kont = kont;
    prot(ip).mezo = parameter_panelek(fig, kg, prot(ip));
end

% Várható értékek: a paraméterekből, szimuláció nélkül (élőben frissül)
gi   = uigridlayout(uipanel(bal, 'Title', 'Várható értékek', ...
    'FontWeight', 'bold'), [2 1], 'RowHeight', {'fit', 'fit'}, 'RowSpacing', 2, 'Padding', [8 6 8 6]);
info = uilabel(gi, 'Text', '', 'VerticalAlignment', 'top');
figy = uilabel(gi, 'Text', '', 'WordWrap', 'on', 'FontColor', piros());

%% Jobb oldal: gombok és állapot, eredménytáblázat, a szkript kiírása
jobb      = uigridlayout(fo, [3 1], 'RowHeight', {44, '1x', 200}, 'Padding', [4 0 0 0]);
fent      = uigridlayout(jobb, [1 3], 'ColumnWidth', {170, 190, '1x'}, 'RowHeight', {'1x'}, ...
    'Padding', [0 0 0 0]);
gomb      = uibutton(fent, 'Text', 'Szimuláció indítása', 'FontWeight', 'bold', ...
    'BackgroundColor', [42 120 214]/255, 'FontColor', [1 1 1], ...
    'ButtonPushedFcn', @(~, ~) inditas(fig));
alap_gomb = uibutton(fent, 'Text', '', 'ButtonPushedFcn', @(~, ~) alap_visszaallit(fig));
allapot   = uilabel(fent, 'Text', '', 'FontSize', 13, 'FontWeight', 'bold', 'WordWrap', 'on');
tabla     = uitable(jobb, 'ColumnName', {'Mennyiség'; 'Érték'}, 'RowName', {}, ...
    'ColumnWidth', {'1x', 200}, 'Data', cell(0, 2));
naplo_p   = uipanel(jobb, 'Title', '', 'FontWeight', 'bold');
naplo     = uitextarea(uigridlayout(naplo_p, [1 1], 'Padding', [4 4 4 4]), ...
    'Editable', 'off', 'FontName', 'Consolas');

% Az ablak állapota: a visszahívások (callback) innen érik el a vezérlőket.
u = struct('prot', {prot}, 'aktiv', aktiv, 'bal', bal, 'valaszto', valaszto, 'info', info, ...
    'figy', figy, 'allapot', allapot, 'tabla', tabla, 'naplo', naplo, 'naplo_p', naplo_p, ...
    'gomb', gomb, 'alap_gomb', alap_gomb);
u = nezet_beallit(u, aktiv);
fig.UserData = u;
varhato_frissit(fig);

if nargout == 0, clear fig; end
end


function prot = protokollok(mappa)
% A két protokoll leírása. A P paramétertábla oszlopai:
%   1 név a szkriptben      2 felirat           3 mértékegység a felületen
%   4 skála (a szkriptbeli érték = kijelzett érték * skála)
%   5 [min max] a kijelzett értékre; listánál a választható elemek
%   6 típus: 'valós' | 'egész' | 'kapcsoló' (0/1, jelölőnégyzet)
%            | 'lista' (legördülő lista; a szkriptben az elemek sorszáma: 0, 1, ...)
%   7 panel (a cimek sorszáma)
% Hogy egy paraméternek hány mezője van, azt a szkriptbeli alapérték mérete dönti el:
%   két oszlop -> két mező egymás mellett, a panel fejléce szerint (pl. D0 / D1)
%   több sor   -> soronként külön mezősor, a sorcímke szerint (pl. Alice / Bob)

b.nev      = 'BB84';
b.leiras   = 'BB84 (prepare-and-measure)';
b.fajl     = fullfile(mappa, 'bb84.m');
b.cimek    = {'Forrás és futás', 'Támadás (Eve)', 'Csatorna', 'Bob detektorai', ...
              'Romlás: csatorna (a futás végére)', 'Romlás: detektorok (a futás végére)', 'Utófeldolgozás'};
b.fejlec   = {{}, {}, {}, {'D0 (bit 0)', 'D1 (bit 1)'}, {}, {'D0 (bit 0)', 'D1 (bit 1)'}, {}};
b.sorcimke = {};
b.P = {
    'f_rep',       'Órajel',                       'MHz',    1e6,   [0 Inf],  'valós',    1
    'T_sim',       'Szimulált idő',                's',      1,     [0 Inf],  'valós',    1
    'forras',      'Fotonforrás',                  '',       1,     {'Csillapított lézer', 'Ideális egyfoton-forrás'}, 'lista', 1
    'mu',          'Átlagos fotonszám',            '',       1,     [0 Inf],  'valós',    1
    'efficient',   'Hatékony BB84',                '',       1,     [0 1],    'kapcsoló', 1
    'p_Z',         'Z-bázis valószínűsége',        '',       1,     [0 1],    'valós',    1
    'tamadas',     'Támadás',                      '',       1,     {'Nincs támadás', 'Elfog és továbbküld'}, 'lista', 2
    'p_ir',        'Elfogott pulzusok aránya',     '',       1,     [0 1],    'valós',    2
    'p_Z_eve',     'Eve Z-bázisának valószínűsége', '',      1,     [0 1],    'valós',    2
    'L',           'Távolság',                     'km',     1,     [0 Inf],  'valós',    3
    'alpha',       'Csillapítás',                  'dB/km',  1,     [0 Inf],  'valós',    3
    'p_bf',        'Bit-flip valószínűsége',       '',       1,     [0 1],    'valós',    3
    'p_dep',       'Depolarizáció valószínűsége',  '',       1,     [0 1],    'valós',    3
    'eta_D',       'Detektor-hatásfok',            '',       1,     [0 1],    'valós',    4
    'lambda_dark', 'Sötétszámlálási ráta',         'Hz',     1,     [0 Inf],  'valós',    4
    'p_ap',        'Afterpulse valószínűsége',     '',       1,     [0 1],    'valós',    4
    'tau_dead',    'Holtidő',                      'ns',     1e-9,  [0 Inf],  'valós',    4
    'T_gate',      'Kapuszélesség',                'ps',     1e-12, [0 Inf],  'valós',    4
    'sigma_jit',   'Jitter (1 szigma)',            'ps',     1e-12, [0 Inf],  'valós',    4
    'tau_ap',      'Csapda élettartama',           'ns',     1e-9,  [0 Inf],  'valós',    4
    'romlas_dep',  'Depolarizáció növekedése',     '%',      1e-2,  [0 Inf],  'valós',    5
    'romlas_bf',   'Bit-flip növekedése',          '%',      1e-2,  [0 Inf],  'valós',    5
    'romlas_eta',  'Detektor-hatásfok csökkenése', '%',      1e-2,  [0 100],  'valós',    6
    'romlas_dark', 'Sötétzaj-ráta növekedése',     '%',      1e-2,  [0 Inf],  'valós',    6
    'v_pe',        'Mintavételi arány',            '',       1,     [0 1],    'valós',    7
    'Q_tol',       'QBER-küszöb',                  '%',      1e-2,  [0 50],   'valós',    7
    'eps_pe',      'Becslés hibavalószínűsége',    '',       1,     [0 1],    'valós',    7
    'n_frame',     'Frame-hossz',                  'bit',    1,     [1 Inf],  'egész',    7
    'n_pass',      'Cascade-körök',                '',       1,     [1 Inf],  'egész',    7
    't_conf',      'Hash-hossz',                   'bit',    1,     [1 Inf],  'egész',    7
    };

m.nev      = 'BBM92';
m.leiras   = 'BBM92 (összefonódott párok)';
m.fajl     = fullfile(mappa, 'bbm92.m');
m.cimek    = {'Futás', 'Csatorna', 'Alice és Bob detektorai', 'Romlás: csatorna (a futás végére)', ...
              'Romlás: detektorok (a futás végére)', 'Utófeldolgozás'};
m.fejlec   = {{}, {'Alice oldala', 'Bob oldala'}, {'D0 (bit 0)', 'D1 (bit 1)'}, {'Alice oldala', 'Bob oldala'}, ...
              {'D0 (bit 0)', 'D1 (bit 1)'}, {}};
m.sorcimke = {'Alice', 'Bob'};
m.P = {
    'f_rep',       'Órajel',                       'MHz',    1e6,   [0 Inf],  'valós',    1
    'T_sim',       'Szimulált idő',                's',      1,     [0 Inf],  'valós',    1
    'L_A',         'Távolság: forrás – Alice',     'km',     1,     [0 Inf],  'valós',    2
    'L_B',         'Távolság: forrás – Bob',       'km',     1,     [0 Inf],  'valós',    2
    'alpha',       'Csillapítás',                  'dB/km',  1,     [0 Inf],  'valós',    2
    'p_bf',        'Bit-flip valószínűsége',       '',       1,     [0 1],    'valós',    2
    'p_dep',       'Depolarizáció valószínűsége',  '',       1,     [0 1],    'valós',    2
    'eta_D',       'Detektor-hatásfok',            '',       1,     [0 1],    'valós',    3
    'lambda_dark', 'Sötétzaj-ráta',                'Hz',     1,     [0 Inf],  'valós',    3
    'p_ap',        'Afterpulse-valószínűség',      '',       1,     [0 1],    'valós',    3
    'tau_dead',    'Holtidő',                      'ns',     1e-9,  [0 Inf],  'valós',    3
    'T_gate',      'Kapuszélesség',                'ps',     1e-12, [0 Inf],  'valós',    3
    'sigma_jit',   'Jitter (1 szigma)',            'ps',     1e-12, [0 Inf],  'valós',    3
    'tau_ap',      'Csapda élettartama',           'ns',     1e-9,  [0 Inf],  'valós',    3
    'romlas_dep',  'Depolarizáció növekedése',     '%',      1e-2,  [0 Inf],  'valós',    4
    'romlas_bf',   'Bit-flip növekedése',          '%',      1e-2,  [0 Inf],  'valós',    4
    'romlas_eta',  'Hatásfok csökkenése',          '%',      1e-2,  [0 100],  'valós',    5
    'romlas_dark', 'Sötétzaj növekedése',          '%',      1e-2,  [0 Inf],  'valós',    5
    'v_pe',        'Mintavételi arány',            '',       1,     [0 1],    'valós',    6
    'Q_tol',       'QBER-küszöb',                  '%',      1e-2,  [0 50],   'valós',    6
    'eps_pe',      'Becslés hibavalószínűsége',    '',       1,     [0 1],    'valós',    6
    'n_frame',     'Frame-hossz',                  'bit',    1,     [1 Inf],  'egész',    6
    'n_pass',      'Cascade-körök',                '',       1,     [1 Inf],  'egész',    6
    't_conf',      'Hash-hossz',                   'bit',    1,     [1 Inf],  'egész',    6
    };

prot = [b, m];
[prot.alap]  = deal([]);                % a szkriptből beolvasott alapértékek
[prot.kont]  = deal([]);                % a protokoll paneljeit tartalmazó tároló
[prot.mezo]  = deal([]);                % mezo.(név): a paraméter beviteli mezője(i)
[prot.nezet] = deal([]);                % a protokoll utolsó eredménye (váltáskor megmarad)
end


function mezo = parameter_panelek(fig, szulo, pr)
% A protokoll paramétereinek panelei a szulo rácsban; visszaadja a beviteli mezőket
P    = pr.P;
mezo = struct();
for pn = 1:numel(pr.cimek)
    sorok  = find([P{:,7}] == pn);
    meret  = cell2mat(arrayfun(@(i) size(pr.alap.(P{i,1})), sorok', 'UniformOutput', false));
    ketoszlop = any(meret(:,2) > 1);    % van-e kétoszlopos paraméter (fejléc kell)
    n_sor  = sum(meret(:,1)) + ketoszlop;
    g = uigridlayout(uipanel(szulo, 'Title', pr.cimek{pn}, 'FontWeight', 'bold'), [n_sor 4], ...
        'ColumnWidth', {'1x', 85, 85, 45}, 'RowHeight', repmat({21}, 1, n_sor), ...
        'RowSpacing', 2, 'Padding', [8 5 8 5]);
    sor = 1;
    fej_kesz = ~ketoszlop;
    for i = sorok
        nev = P{i,1};
        ert = pr.alap.(nev) / P{i,4};   % a felületen mutatott mértékegységben
        h   = [];
        if ~fej_kesz && size(ert, 2) > 1   % fejléc az első kétoszlopos paraméter fölé
            cimke(g, pr.fejlec{pn}{1}, sor, 2, 'center');
            cimke(g, pr.fejlec{pn}{2}, sor, 3, 'center');
            sor = sor + 1;
            fej_kesz = true;
        end
        for r = 1:size(ert, 1)          % mátrixnál soronként (pl. Alice, Bob) egy mezősor
            if size(ert, 1) > 1
                felirat = sprintf('%s – %s (%s)', P{i,2}, pr.sorcimke{r}, nev);
            else
                felirat = sprintf('%s (%s)', P{i,2}, nev);   % felirat (név a szkriptben)
            end
            cimke(g, felirat, sor, 1, 'left');
            switch P{i,6}
                case 'kapcsoló'         % be/ki kapcsoló (0/1 a szkriptben): jelölőnégyzet
                    hr = uicheckbox(g, 'Text', '', 'Value', ert ~= 0, ...
                        'ValueChangedFcn', @(~, ~) varhato_frissit(fig));
                    hr.Layout.Row    = sor;
                    hr.Layout.Column = [2 3];
                case 'lista'            % legördülő lista: az 5. oszlop elemei, a szkriptben 0, 1, ...
                    hr = uidropdown(g, 'Items', P{i,5}, 'ItemsData', 0:numel(P{i,5})-1, 'Value', ert, ...
                        'ValueChangedFcn', @(~, ~) varhato_frissit(fig));
                    hr.Layout.Row    = sor;
                    hr.Layout.Column = [2 3];
                otherwise
                    egesz = strcmp(P{i,6}, 'egész');
                    if egesz, formatum = '%.0f'; else, formatum = '%.4g'; end   % egész: 10000, nem 1e+04
                    hr = matlab.ui.control.NumericEditField.empty;
                    for d = 1:size(ert, 2)   % kétoszlopos paraméternél két mező
                        hr(d) = uieditfield(g, 'numeric', 'Value', kerekit(ert(r,d)), 'Limits', P{i,5}, ...
                            'RoundFractionalValues', egesz, 'ValueDisplayFormat', formatum, ...
                            'ValueChangedFcn', @(~, ~) varhato_frissit(fig));
                        hr(d).Layout.Row    = sor;
                        hr(d).Layout.Column = 1 + d;
                    end
                    if isscalar(hr), hr.Layout.Column = [2 3]; end
            end
            cimke(g, P{i,3}, sor, 4, 'left');
            h   = [h, hr];              %#ok<AGROW> a mezők soronként, balról jobbra
            sor = sor + 1;
        end
        mezo.(nev) = h;
    end
end
end


function alap = alapertekek(fajl, nevek)
% Az alapértékek a szkriptből: az első "név = érték;" kezdetű sor. Több soros mátrixnál
% a sorok közti megjegyzéseket ("% Alice") és sortöréseket elhagyja.
szoveg = fileread(fajl, 'Encoding', 'UTF-8');
alap   = struct();
for i = 1:numel(nevek)
    tok   = regexp(szoveg, param_minta(nevek{i}), 'tokens', 'once', 'lineanchors');
    ertek = [];
    if ~isempty(tok)
        szam  = regexprep(tok{2}, '%[^\n]*', '');       % megjegyzések a mátrix soraiban
        szam  = regexprep(szam, '\s+', ' ');            % sortörések
        ertek = str2num(szam); %#ok<ST2NM> % a [0.10, 0.10] alakú vektorok miatt kell
    end
    if isempty(ertek)
        error('qkd_gui:alapertek', 'Nem találom a(z) %s alapértékét a %s fájlban.', nevek{i}, fajl);
    end
    alap.(nevek{i}) = ertek;
end
end


function minta = param_minta(nev)
% Egy paraméter sora a szkriptben: "név = érték;" (a sor elején, utána jöhet megjegyzés)
%   1. csoport: "név = "    2. csoport: az érték    3. csoport: ";"
% Az érték szögletes zárójelben több sorra is átnyúlhat, és pontosvesszőt (sorhatárt)
% is tartalmazhat: [200, 200;  % ráta [Hz]: Alice <újsor> 200, 200]. A zárójelen belül a
% megjegyzést a sor végéig egészben átlépi, így az abban lévő "]" nem zárja le az értéket.
minta = ['^([ \t]*' nev '[ \t]*=[ \t]*)(\[(?:[^\]%]|%[^\n]*)*\]|[^;%\n\[]+)(;)'];
end


function par = parameterek(pr)
% A mezők értékei SI-egységekben, a szkript változóneveivel és az alapérték alakjában
par = struct();
for i = 1:size(pr.P, 1)
    nev = pr.P{i,1};
    sz  = size(pr.alap.(nev));
    v   = double([pr.mezo.(nev).Value]);           % soronként, balról jobbra
    par.(nev) = reshape(v, fliplr(sz)).' * pr.P{i,4};
end
end


function rh = sor_magassagok(n_p, aktiv)
% A bal oldali rács sormagasságai: választó, a protokollok tárolói (csak az aktív
% látszik, a többi 0 magas), várható értékek
rh = [{52}, repmat({0}, 1, n_p), {'fit'}];
rh{1 + aktiv} = 'fit';
end


function varhato_frissit(fig)
% A paraméterekből számolt várható értékek a kiválasztott protokollra
u   = fig.UserData;
pr  = u.prot(u.aktiv);
par = parameterek(pr);
switch pr.nev
    case 'BB84',  [info, figy] = varhato_bb84(pr, par);
    case 'BBM92', [info, figy] = varhato_bbm92(par);
end
u.info.Text = info;
if isempty(figy)
    u.figy.Text = '';
else
    u.figy.Text = figy(:);              % a Text soronként egy cellát vár (N x 1)
end
end


function [info, figy] = varhato_bb84(pr, par)
% BB84: a bb84.m "várt" képleteivel; a mezők engedélyezése is itt van
T      = 10^(-par.alpha * par.L / 10);                                   % átvitel
N      = round(par.T_sim * par.f_rep);                                   % pulzusok
% Romlásnál a futás átlagos (a közepén érvényes) értékeivel számol, a QBER-t a végén is;
% a hatásfok és a sötétzaj romlása detektoronkénti
rom    = [par.romlas_dep, par.romlas_bf];
eta_a  = mean(par.eta_D .* (1 - par.romlas_eta/2));
egyf   = par.forras ~= 0;               % ideális egyfoton-forrás (különben csillapított lézer)
if egyf
    p_n   = [0, 1, 0];                  % mindig pontosan 1 foton
    p_jel = T * eta_a;                  % jelklikk / pulzus
else
    p_n   = [exp(-par.mu), par.mu*exp(-par.mu), 1 - exp(-par.mu)*(1 + par.mu)];   % P(n=0), P(n=1), P(n>=2)
    p_jel = 1 - exp(-par.mu * T * eta_a);
end
p_prim = p_jel + sum(par.lambda_dark .* (1 + par.romlas_dark/2)) * par.T_gate;   % detekció / pulzus
hat    = par.efficient ~= 0;            % efficient BB84-e (a normál BB84-ben p_Z = 0.5)
if hat, pz = par.p_Z; else, pz = 0.5; end
n_sift = N * p_prim * (pz^2 + (1 - pz)^2);   % várható siftelt bitek (csak a figyelmeztetéshez)
tam    = par.tamadas ~= 0;              % van-e támadás (intercept-resend)

% Várt QBER bázisonként (csak a küszöb-figyelmeztetéshez), sötétzaj és afterpulse nélkül:
% a csatorna zaja (mint a bb84.m-ben), és Eve rossz bázisú méréseinél 1/2 hiba
r_b    = tam * par.p_ir * [1 - par.p_Z_eve, par.p_Z_eve];   % P(Eve rossz bázisban mért)
qber   = @(pd, pb) (1 - r_b) .* [pb*(1 - 2*pd/3) + (1 - pb)*2*pd/3, 2*pd/3] + r_b / 2;
e_v    = qber(par.p_dep * (1 + rom(1)/2), par.p_bf * (1 + rom(2)/2));   % a futás átlaga
e_vege = qber(par.p_dep * (1 + rom(1)),   par.p_bf * (1 + rom(2)));     % a futás végén
if hat                                  % amit a paraméterbecslés lát:
    e_teszt = e_v(2);  e_teszt_vege = e_vege(2);                % efficient: az X-teszt
else
    e_teszt = mean(e_v);  e_teszt_vege = mean(e_vege);          % normál: vegyes minta
end

% Csak az adott protokollban, forrásnál és támadásnál használt mezők szerkeszthetők
pr.mezo.p_Z.Enable     = hat;
pr.mezo.v_pe.Enable    = ~hat;
pr.mezo.mu.Enable      = ~egyf;         % az átlagos fotonszám csak a lézernél számít
pr.mezo.p_ir.Enable    = tam;
pr.mezo.p_Z_eve.Enable = tam;

if egyf
    forras_sor = 'Forrás: ideális egyfoton-forrás, minden pulzusban pontosan 1 foton';
else
    forras_sor = sprintf('Forrás: P(n=0) = %.3g%%, P(n=1) = %.3g%%, P(n≥2) = %.3g%%', 100*p_n);
end
info = {
    sprintf('Csatorna: %.3g dB veszteség, átvitel T = %.3g', par.alpha * par.L, T)
    sprintf('Pulzusok: %s  (%g s × %g MHz)', ezres(N), par.T_sim, par.f_rep / 1e6)
    forras_sor
    };
if tam, ok = 'Eve lebukik'; else, ok = 'túl nagy a zaj'; end
figy = figyelmeztetesek(par, n_sift, e_teszt, e_teszt_vege, ok);
end


function [info, figy] = varhato_bbm92(par)
% BBM92: a bbm92.m "várt" képleteinek egyszerűsített változata (holtidő és afterpulse nélkül)
% Romlásnál a futás átlagos (a közepén érvényes) értékeivel számol, a QBER-t a végén is;
% a csatorna romlása oldalankénti, a hatásfoké és a sötétzajé detektoronkénti
% (sor: Alice, Bob; oszlop: D0, D1)
T       = 10.^(-par.alpha * [par.L_A, par.L_B] / 10);   % átvitel oldalanként (Alice, Bob)
N       = round(par.T_sim * par.f_rep);                  % párok

% Várt QBER (csak a küszöb-figyelmeztetéshez), a minta fele Z, fele X; és a koincidencia
% egyező bázisnál, a detektoronkénti hatásfokkal
[e_teszt, c] = bbm92_qber(par.p_dep .* (1 + par.romlas_dep/2), par.p_bf .* (1 + par.romlas_bf/2), ...
    par.eta_D .* (1 - par.romlas_eta/2));                % a futás átlaga
e_teszt_vege = bbm92_qber(par.p_dep .* (1 + par.romlas_dep), par.p_bf .* (1 + par.romlas_bf), ...
    par.eta_D .* (1 - par.romlas_eta));                  % a futás végén
n_sift  = N * prod(T) * c / 2;          % a párok fele egyező bázisú, ezekből koincidencia

info = {
    sprintf('Csatorna: Alice oldala %.3g dB (T = %.3g), Bob oldala %.3g dB (T = %.3g)', ...
        par.alpha * par.L_A, T(1), par.alpha * par.L_B, T(2))
    sprintf('Párok: %s  (%g s × %g MHz)', ezres(N), par.T_sim, par.f_rep / 1e6)
    'Forrás: minden pulzusban egy összefonódott pár, |Φ+⟩'
    };
figy = figyelmeztetesek(par, n_sift, e_teszt, e_teszt_vege, 'túl nagy a zaj');
end


function [e, c] = bbm92_qber(pd, pb, eta)
% BBM92: a pár várt QBER-je a két bázis átlagaként (e), és a koincidencia esélye egyező
% bázisnál, az átvitel nélkül (c). pd, pb oldalanként [Alice, Bob]; eta: sor = oldal,
% oszlop = D0, D1. A pár bitjei akkor térnek el, ha pontosan az egyik oldalon fordult a
% bit (mint a bbm92.m-ben); eltérő hatásfokú detektoroknál a hibás és a jó párok más
% eséllyel detektálódnak.
qd      = 2 * pd / 3;
e_oldal = [pb .* (1 - qd) + (1 - pb) .* qd; qd];       % sor: Z, X; oszlop: Alice, Bob oldala
e_b     = e_oldal(:,1) .* (1 - e_oldal(:,2)) + (1 - e_oldal(:,1)) .* e_oldal(:,2);
w_jo    = eta(1,1)*eta(2,1) + eta(1,2)*eta(2,2);       % egyező bitek: D0-D0, D1-D1
w_rossz = eta(1,1)*eta(2,2) + eta(1,2)*eta(2,1);       % eltérő bitek: D0-D1, D1-D0
e       = mean(e_b * w_rossz ./ (e_b * w_rossz + (1 - e_b) * w_jo));
c       = mean(((1 - e_b) * w_jo + e_b * w_rossz) / 2);
end


function figy = figyelmeztetesek(par, n_sift, e_teszt, e_teszt_vege, ok)
% Figyelmeztetések (egyszerre több is lehet, soronként). e_teszt: a futás átlagos várt
% QBER-je, e_teszt_vege: a futás végén (romlás nélkül a kettő ugyanaz)
figy = {};
if par.f_rep > 0 && par.T_gate > 1 / par.f_rep
    figy{end+1} = 'Hiba: a kapu (T_gate) hosszabb, mint a pulzusperiódus (1/f_rep).';
end
if n_sift < 1e4
    figy{end+1} = 'Figyelem: kevés siftelt bit (< 10 000), a QBER-becslés pontatlan lesz. Növeld a szimulált időt.';
end
if e_teszt > par.Q_tol
    figy{end+1} = sprintf('Figyelem: várt QBER ≈ %.1f%% > %.3g%% (küszöb): a protokoll leáll, %s.', ...
        100*e_teszt, 100*par.Q_tol, ok);
elseif e_teszt_vege > par.Q_tol
    figy{end+1} = sprintf('Figyelem: a romlás miatt a futás végére a várt QBER ≈ %.1f%% > %.3g%% (küszöb).', ...
        100*e_teszt_vege, 100*par.Q_tol);
end
end


function protokoll_valt(fig, ip)
% A protokollválasztó: a másik protokoll paneljei és utolsó eredménye jelenik meg
u = fig.UserData;
if ip == u.aktiv, return; end
u.prot(u.aktiv).nezet = struct('adat', {u.tabla.Data}, 'naplo', {u.naplo.Value}, ...
    'allapot', {u.allapot.Text}, 'hiba', isequal(u.allapot.FontColor, piros()));
for k = 1:numel(u.prot)
    u.prot(k).kont.Visible = (k == ip);
end
u.bal.RowHeight = sor_magassagok(numel(u.prot), ip);
u = nezet_beallit(u, ip);
fig.UserData = u;
varhato_frissit(fig);
end


function u = nezet_beallit(u, ip)
% A jobb oldal a kiválasztott protokollra: feliratok, és az utolsó eredménye (ha volt)
u.aktiv = ip;
[~, szkript, kit] = fileparts(u.prot(ip).fajl);
u.alap_gomb.Text  = sprintf('Alapértékek a %s%s-ből', szkript, kit);
u.naplo_p.Title   = sprintf('A %s%s kiírása', szkript, kit);
n = u.prot(ip).nezet;
if isempty(n)
    u.tabla.Data  = cell(0, 2);
    u.naplo.Value = {'A futás után itt jelenik meg a szkript teljes konzolkiírása.'};
    u.allapot.Text = 'Add meg a paramétereket, majd indítsd el a szimulációt.';
    u.allapot.FontColorMode = 'auto';
else
    u.tabla.Data   = n.adat;
    u.naplo.Value  = n.naplo;
    u.allapot.Text = n.allapot;
    if n.hiba
        u.allapot.FontColor = piros();
    else
        u.allapot.FontColorMode = 'auto';
    end
end
end


function inditas(fig)
% "Szimuláció indítása": a kiválasztott protokoll szkriptjének futtatása a mezők értékeivel
varhato_frissit(fig);
u   = fig.UserData;
pr  = u.prot(u.aktiv);
par = parameterek(pr);
if par.f_rep <= 0 || par.T_sim <= 0
    uialert(fig, 'Az órajel és a szimulált idő legyen pozitív.', 'Hibás paraméter');
    return;
end
if par.T_gate > 1 / par.f_rep
    uialert(fig, 'A kapu (T_gate) nem lehet hosszabb a pulzusperiódusnál (1/f_rep).', 'Hibás paraméter');
    return;
end

[~, szkript, kit] = fileparts(pr.fajl);
N = round(par.T_sim * par.f_rep);
vezerlok(u, 'off');                     % futás közben se indítani, se protokollt váltani
u.allapot.Text          = 'A szimuláció fut...';
u.allapot.FontColorMode = 'auto';      % a téma (világos/sötét) szerinti alapszín
dlg = uiprogressdlg(fig, 'Title', [pr.nev ' szimuláció'], 'Indeterminate', 'on', ...
    'Message', sprintf('%s pulzus szimulálása...', ezres(N)));
drawnow;

t0 = tic;
try
    [ered, naplo] = szkript_futtat(par, pr.fajl);
catch hiba
    close(dlg);
    vezerlok(u, 'on');
    u.allapot.Text      = sprintf('Hiba: a %s%s futása megszakadt.', szkript, kit);
    u.allapot.FontColor = piros();
    % az ideiglenes másolat neve helyett a szkript nevét írja ki (a sorszámok azonosak)
    uialert(fig, regexprep(hiba.message, 'qkd_gui_tp\w*', szkript), ...
        sprintf('Hiba a %s%s futása közben', szkript, kit));
    return;
end
ido = toc(t0);
close(dlg);
vezerlok(u, 'on');
ered.protokoll = pr.nev;
eredmenyek(u, ered, naplo, ido);
end


function vezerlok(u, allas)
% Az indító gomb, az alapérték-gomb és a protokollválasztó engedélyezése
u.gomb.Enable      = allas;
u.alap_gomb.Enable = allas;
u.valaszto.Enable  = allas;
end


function [ered, naplo] = szkript_futtat(par, fajl)
% A szkript (bb84.m vagy bbm92.m) futtatása a felület paramétereivel.
% A szkript szövegében minden paraméter első "név = érték;" sorában az értéket a
% felületére cseréli (pl. "L = 20;" -> "L = 35;", több soros mátrixnál egy sorba).
% Ezt ideiglenes fájlba írja a szkript mellé (így a szkript mappájára hivatkozó sorok,
% pl. egy mentés, ugyanoda mutatnak), lefuttatja, és a végén (hiba esetén is) törli.
szoveg = fileread(fajl, 'Encoding', 'UTF-8');
for nev = fieldnames(par)'
    szoveg = regexprep(szoveg, param_minta(nev{1}), ['$1' mat2str(par.(nev{1}), 15) '$3'], ...
        'once', 'lineanchors');
end

[~, azon]  = fileparts(tempname);       % minden futásnál új név: a Matlab nem használhat régi változatot
ideiglenes = fullfile(fileparts(fajl), ['qkd_gui_' azon '.m']);
fid = fopen(ideiglenes, 'w', 'n', 'UTF-8');
if fid < 0
    error('qkd_gui:iras', 'Nem tudom létrehozni az ideiglenes fájlt: %s', ideiglenes);
end
fprintf(fid, '%s', szoveg);
fclose(fid);
torles = onCleanup(@() delete(ideiglenes));    % a függvény végén (hibánál is) törli
rehash;                                 % a Matlab lássa az új fájlt

[ered, naplo] = szkript_futtatasa(ideiglenes);
end


function [ered, naplo] = szkript_futtatasa(szkript_fajl) %#ok<INUSD> az evalc szövegében használja
% Külön függvény: a szkript (a clear-rel együtt) ennek a munkaterületén fut, így nem
% keveredik a felület változóival. A konzolra írt szöveget az evalc gyűjti össze.
naplo = evalc('run(szkript_fajl)');

% A szkript változói közül ezek kellenek a felületnek (a két protokollé együtt). Ami
% hiányzik, oda a szkript nem jutott el (pl. a QBER-küszöb miatt leállt), vagy az adott
% szkript nem számolja (pl. a BB84-es változók a bbm92.m-ben; a fajl_ered csak akkor
% van, ha egy szkript elmenti az eredményeit, jelenleg egyik sem).
kell = {'N_total', 'f_rep', 'tot_detected', 'tot_double', 'tot_single', 'tot_sifted', 'tot_sifted_b', ...
    'QBER', 'QBER_b', 'a_m', 'fajl_ered', 'efficient', 'k_pe', 'Q_k', ...
    'Q_X', 'Q_up', 'Q_tol', 'n_frames', 'n_kept', 'n_rec', 'leak_kept', 't_conf', ...
    'forras', 'mu', 'tot_det_multi', 'tamadas', 'p_ir', 'p_Z_eve', 'tot_eve', 'tot_eve_b', 'n_eve_rec', ...
    'van_romlas', 'romlas_dep', 'romlas_bf', 'romlas_eta', 'romlas_dark', 'QBER_sz', 'QBER_v_sz'};
ered = struct();
for iv = 1:numel(kell)
    if exist(kell{iv}, 'var') == 1
        ered.(kell{iv}) = eval(kell{iv});
    end
end
if isfield(ered, 'n_rec')
    % maradt-e hiba az egyeztetett kulcsban; a ka, kb a szkriptből jön, ezért kell az eval
    ered.hibas = eval('nnz(ka ~= kb)'); %#ok<EVLCS>
end
end


function eredmenyek(u, e, naplo, ido)
% Az eredmények megjelenítése: táblázat, állapotsor, kiírás
switch e.protokoll
    case 'BB84',  [adat, uzenet] = eredmeny_bb84(e);
    case 'BBM92', [adat, uzenet] = eredmeny_bbm92(e);
end
u.tabla.Data = adat;

if isempty(uzenet)
    T_real = e.N_total / e.f_rep;
    u.allapot.Text = sprintf('Kész (%s): %s bites egyeztetett kulcs (%s bit/s)', ...
        ido_szoveg(ido), ezres(e.n_rec), rata(e.n_rec / T_real));
    if isfield(e, 'fajl_ered')          % ha a szkript elmenti az eredményeket (jelenleg egyik sem)
        [~, nev, kit] = fileparts(e.fajl_ered);
        u.allapot.Text = sprintf('%s, mentve: %s%s', u.allapot.Text, nev, kit);
    end
    u.allapot.FontColorMode = 'auto';
else
    u.allapot.Text      = uzenet;
    u.allapot.FontColor = piros();
end

u.naplo.Value = splitlines(strtrim(naplo));
end


function [adat, uzenet] = eredmeny_bb84(e)
% BB84: az eredménytáblázat sorai és a leállás oka (ha leállt)
T_real = e.N_total / e.f_rep;

% A paraméterbecslés sorai a protokolltól függnek
if e.efficient
    becsles = {
        'X-teszt QBER, Q_X [%]',        ha_van(e, 'Q_X', @szazalek)
        'Fázishiba-korlát, Q_up [%]',   ha_van(e, 'Q_up', @szazalek)
        };
else
    becsles = {
        'Mintabitek (paraméterbecslés)', ha_van(e, 'k_pe', @ezres)
        'Minta QBER, Q_k [%]',           ha_van(e, 'Q_k', @szazalek)
        'Serfling-korlát, Q_up [%]',     ha_van(e, 'Q_up', @szazalek)
        };
end

% Eve sorai csak támadásnál
if e.tamadas
    eve = {
        'Eve: elfogott pulzusok',               sprintf('%s (%s%%)', ezres(e.tot_eve), szam3(100 * e.tot_eve / e.N_total))
        'Eve: ismert siftelt bitek, Z / X [%]', sprintf('%s / %s', ...
            szam3(100 * e.tot_eve_b(1) / max(e.tot_sifted_b(1), 1)), szam3(100 * e.tot_eve_b(2) / max(e.tot_sifted_b(2), 1)))
        'Eve: ismert bitek a kulcsban',         ha_van(e, 'n_eve_rec', @(n) sprintf('%s (%s%%)', ezres(n), szam3(100 * n / max(e.n_rec, 1))))
        };
else
    eve = cell(0, 2);
end

adat = [{
    'Protokoll',                        bb84_nev(e.efficient)
    'Forrás',                           forras_nev(e)
    'Támadás',                          tamadas_nev(e)
    'Elküldött pulzusok',               ezres(e.N_total)
    'Detektált pulzusok',               ezres(e.tot_detected)
    'Dupla klikk (eldobva)',            ezres(e.tot_double)
    'Többfotonos detekciók [%]',        szam3(100 * e.tot_det_multi / max(e.tot_detected, 1))
    'Afterpulse / klikk [%]',           ap_szoveg(e.a_m)
    }; sift_sorok(e, T_real); romlas_sorok(e); becsles; kulcs_sorok(e, T_real); eve];

% Meddig jutott el a szkript
if ~isfield(e, 'Q_up')
    uzenet = sprintf('Leállt: túl kevés a siftelt bit (Z: %d, X: %d). Növeld a szimulált időt.', ...
        e.tot_sifted_b(1), e.tot_sifted_b(2));
elseif e.efficient && e.Q_X > e.Q_tol
    uzenet = sprintf('Leállt: az X-teszt QBER-je (%.2f%%) a %.1f%%-os küszöb fölött van, nincs kulcs.', ...
        100*e.Q_X, 100*e.Q_tol);
elseif ~e.efficient && e.Q_k > e.Q_tol
    uzenet = sprintf('Leállt: a minta QBER-je (%.2f%%) a %.1f%%-os küszöb fölött van, nincs kulcs.', ...
        100*e.Q_k, 100*e.Q_tol);
elseif ~isfield(e, 'n_rec') || e.n_rec == 0
    uzenet = 'Leállt: egy frame sem ment át a megerősítésen, nincs kulcs.';
else
    uzenet = '';
end
if e.tamadas && contains(uzenet, 'küszöb')
    uzenet = [uzenet ' Eve támadása lebukott.'];
end
end


function [adat, uzenet] = eredmeny_bbm92(e)
% BBM92: az eredménytáblázat sorai és a leállás oka (ha leállt)
T_real = e.N_total / e.f_rep;
adat = [{
    'Protokoll',                          'BBM92'
    'Elküldött párok',                    ezres(e.N_total)
    'Egy klikkes pulzusok (Alice / Bob)', sprintf('%s / %s', ezres(e.tot_single(1)), ezres(e.tot_single(2)))
    'Dupla klikk, eldobva (Alice / Bob)', sprintf('%s / %s', ezres(e.tot_double(1)), ezres(e.tot_double(2)))
    'Koincidenciák',                      ezres(e.tot_detected)
    'Afterpulse / klikk [%]',             ap_szoveg(e.a_m)
    }; sift_sorok(e, T_real); romlas_sorok(e); {
    'Mintabitek (paraméterbecslés)',      ha_van(e, 'k_pe', @ezres)
    'Minta QBER, Q_k [%]',                ha_van(e, 'Q_k', @szazalek)
    'Serfling-korlát, Q_up [%]',          ha_van(e, 'Q_up', @szazalek)
    }; kulcs_sorok(e, T_real)];

if ~isfield(e, 'Q_up')
    uzenet = sprintf('Leállt: túl kevés a siftelt bit (Z: %d, X: %d). Növeld a szimulált időt.', ...
        e.tot_sifted_b(1), e.tot_sifted_b(2));
elseif e.Q_k > e.Q_tol
    uzenet = sprintf('Leállt: a minta QBER-je (%.2f%%) a %.1f%%-os küszöb fölött van, nincs kulcs.', ...
        100*e.Q_k, 100*e.Q_tol);
elseif ~isfield(e, 'n_rec') || e.n_rec == 0
    uzenet = 'Leállt: egy frame sem ment át a megerősítésen, nincs kulcs.';
else
    uzenet = '';
end
end


function s = sift_sorok(e, T_real)
% A két protokoll közös sorai: siftelés és QBER
s = {
    'Siftelt bitek (Z / X)',            sprintf('%s / %s', ezres(e.tot_sifted_b(1)), ezres(e.tot_sifted_b(2)))
    'Siftelt kulcsráta [bit/s]',        rata(e.tot_sifted / T_real)
    'QBER, Z-bázis [%]',                qber_szoveg(e.QBER_b(1), e.tot_sifted_b(1))
    'QBER, X-bázis [%]',                qber_szoveg(e.QBER_b(2), e.tot_sifted_b(2))
    'QBER, összesen [%]',               qber_szoveg(e.QBER, e.tot_sifted)
    };
end


function s = romlas_sorok(e)
% Romlásnál (mindkét protokoll): a beállított romlás paraméterenként (ami nem 0), és a
% QBER a futás első és utolsó szakaszában (mért, várt)
if ~isfield(e, 'van_romlas') || ~e.van_romlas
    s = cell(0, 2);
    return;
end
idoben = @(b) sprintf('%.2f → %.2f (várt %.2f → %.2f)', 100 * e.QBER_sz(1,b), 100 * e.QBER_sz(end,b), ...
    100 * e.QBER_v_sz(1,b), 100 * e.QBER_v_sz(end,b));
s = [romlas_sor('depolarizáció', e.romlas_dep, '+', 'Alice / Bob oldala')
     romlas_sor('bit-flip', e.romlas_bf, '+', 'Alice / Bob oldala')
     romlas_sor('detektor-hatásfok', e.romlas_eta, '-', 'D0 / D1')
     romlas_sor('sötétzaj-ráta', e.romlas_dark, '+', 'D0 / D1')
     {'QBER Z, a futás eleje → vége [%]', idoben(1)
      'QBER X, a futás eleje → vége [%]', idoben(2)}];
end


function s = romlas_sor(nev, r, jel, ketto)
% Egy paraméter romlása a futás végére, egy táblázatsorban (ha nem 0). Ha az elemei
% eltérnek, elemenként: kételemű vektornál a ketto felirat szerint (D0 / D1, illetve
% Alice / Bob oldala), 2 x 2-es mátrixnál Alice D0, D1 / Bob D0, D1.
sz = @(x) rom_szazalek(x, jel);
if all(r(:) == 0)
    s = cell(0, 2);
elseif all(r(:) == r(1))
    s = {['Romlás: ' nev], sz(r(1))};
elseif isrow(r)
    s = {sprintf('Romlás: %s (%s)', nev, ketto), sprintf('%s / %s', sz(r(1)), sz(r(2)))};
else
    s = {['Romlás: ' nev ' (Alice D0, D1 / Bob D0, D1)'], ...
        sprintf('%s, %s / %s, %s', sz(r(1,1)), sz(r(1,2)), sz(r(2,1)), sz(r(2,2)))};
end
end


function t = rom_szazalek(x, jel)
% A romlás százalékban, előjellel (0-nál előjel nélkül); nagy értéknél ezres tagolással
x = 100 * x;
if x == 0, t = '0%'; return; end
if x >= 1000, t = ezres(x); else, t = szam3(x); end
t = [jel t '%'];
end


function s = kulcs_sorok(e, T_real)
% A két protokoll közös sorai: hibajavítás, megerősítés, egyeztetett kulcs
s = {
    'Átment frame-ek',                  ha_van(e, 'n_kept', @(n) sprintf('%d / %d', n, e.n_frames))
    'Egyeztetett kulcs [bit]',          ha_van(e, 'n_rec', @ezres)
    'Egyeztetett kulcsráta [bit/s]',    ha_van(e, 'n_rec', @(n) rata(n / T_real))
    'Nyilvános bitek (paritás + hash)', ha_van(e, 'n_kept', @(n) ezres(e.leak_kept + e.t_conf * n))
    'Maradék hiba a kulcsban',          ha_van(e, 'hibas', @ezres)
    };
end


function alap_visszaallit(fig)
% "Alapértékek a ...-ből": a kiválasztott protokoll mezőinek visszaállítása (a szkriptet
% újra beolvassa)
u  = fig.UserData;
pr = u.prot(u.aktiv);
try
    alap = alapertekek(pr.fajl, pr.P(:,1));
catch hiba
    uialert(fig, hiba.message, 'Nem sikerült beolvasni az alapértékeket');
    return;
end
for i = 1:size(pr.P, 1)
    nev = pr.P{i,1};
    ert = (alap.(nev) / pr.P{i,4}).';  % soronként, balról jobbra, ahogy a mezők
    h   = pr.mezo.(nev);
    for d = 1:min(numel(ert), numel(h))
        if strcmp(pr.P{i,6}, 'kapcsoló')
            h(d).Value = ert(d) ~= 0;   % jelölőnégyzet: logikai érték
        else
            h(d).Value = kerekit(ert(d));
        end
    end
end
varhato_frissit(fig);
end


%% Apró segédfüggvények
function s = bb84_nev(efficient)
if efficient, s = 'efficient BB84'; else, s = 'normál BB84'; end
end

function s = forras_nev(e)
if e.forras
    s = 'ideális egyfoton-forrás';
else
    s = sprintf('csillapított lézer (μ = %.3g)', e.mu);
end
end

function s = tamadas_nev(e)
if e.tamadas
    s = sprintf('intercept-resend (%s%%, P(Z) = %.3g)', szam3(100 * e.p_ir), e.p_Z_eve);
else
    s = 'nincs';
end
end

function c = piros()
c = [208 59 59]/255;
end

function s = qber_szoveg(q, n)
% QBER százalékban, ± 1 szigma statisztikus hibával
s = sprintf('%.3f ± %.3f', 100*q, 100*sqrt(q .* (1-q) ./ max(n, 1)));
end

function s = szazalek(x)
s = sprintf('%.3f', 100*x);
end

function s = ap_szoveg(x)
% Az afterpulse-arány 1 MHz-en nagyon kicsi lehet, ezért értékes jegyekre
s = sprintf('%.3g', 100*x);
end

function s = szam3(x)
% Szám 3 értékes jegyre: 9.0703 -> '9.07', 118.57 -> '119'
s = sprintf('%.3g', x);
end

function l = cimke(g, szoveg, sor, oszlop, igazitas)
l = uilabel(g, 'Text', szoveg, 'HorizontalAlignment', igazitas);
l.Layout.Row    = sor;
l.Layout.Column = oszlop;
end

function s = ha_van(e, nev, f)
% A szkript egy változója kiírva, vagy '–', ha a szkript oda nem jutott el
if isfield(e, nev)
    s = f(e.(nev));
else
    s = '–';
end
end

function x = kerekit(x)
% A mértékegység-váltás kerekítési hibája nélkül (pl. 50e-9 / 1e-9 = 50.000000000000007)
x = round(x, 10, 'significant');
end

function s = ezres(x)
% Egész szám ezres tagolással: 10000000 -> '10 000 000'
s = regexprep(sprintf('%d', round(x)), '(\d)(?=(\d{3})+$)', '$1 ');
end

function s = rata(x)
% Ráta kiírása: 13800 -> '13 800', 0.0412 -> '0.0412'
if x >= 1000
    s = ezres(x);
else
    s = sprintf('%.3g', x);
end
end

function s = ido_szoveg(t)
if t < 1
    s = '1 s alatt';
elseif t < 120
    s = sprintf('%.0f s', t);
elseif t < 7200
    s = sprintf('%.0f perc', t / 60);
else
    s = sprintf('%.1f óra', t / 3600);
end
end
