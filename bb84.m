% --- BB84 szimuláció: Alice -> zajos, csillapító csatorna -> Bob (detektorokkal, afterpulse) ---
% Sűrűségmátrixos leírás, csillapított lézer forrás, a csatornában bit-flip és
% depolarizáló zaj + csillapítás, Bobnál nem ideális, afterpulse-os detektorok.
%
%   Alice:    véletlen bit + bázis -> rho = |psi><psi| (a 4 állapot egyike)
%   Forrás:   választható (forras):
%             0: csillapított lézer (gyenge koherens pulzus): a pulzus fotonszáma
%                Poisson-eloszlású, P(n) = exp(-mu) mu^n / n!, így egy pulzusban 0, 1
%                vagy több foton is lehet.
%             1: ideális egyfoton-forrás: minden pulzusban pontosan egy foton.
%             Minden foton ugyanabban, Alice állapotában van.
%             A fotonok egymástól függetlenül haladnak át a csatornán (veszteség, zaj),
%             és mindegyik a saját POVM-je szerint ér el egy detektort vagy vész el.
%             Küszöbdetektor: egy detektor kattan, ha legalább egy foton eléri.
%             Több foton két detektort is elérhet -> dupla klikk.
%   Csatorna: Kraus-operátorok, rho -> sum_k K_k rho K_k'
%             depolarizáció: rho -> (1-p) rho + p/3 (X rho X + Y rho Y + Z rho Z)
%             bit-flip:      rho -> (1-p) rho + p X rho X
%             csillapítás:   rho -> T rho
%   Bob mérés: POVM, E_k = eta_k * Pi_k  (detektor-hatásfok)
%             P(D0) = Tr(E_0 rho_B), P(D1) = Tr(E_1 rho_B), a maradék: nincs jelklikk
%   Detektorok (a qkdsim_v1 alapján): jitter, sötétzaj, kapuzás, holtidő,
%             dupla klikk -> eldobva
%   Afterpulse: egy lavina p_ap eséllyel csapdába ejt egy töltéshordozót, amely
%             Exp(tau_ap) idő múlva szabadul fel. Ha ez a holtidő után, egy kapun
%             belül történik, ugyanaz a detektor hamis klikket ad, ami újabb
%             afterpulse-t indíthat.
%   Sifting:  csak a detektált ÉS egyező bázisú pulzusok maradnak
%   Utófeldolgozás
%
%   Efficient BB84:
%   Alice és Bob nem 1/2, hanem p_Z valószínűséggel választja a Z bázist, így a
%   siftelés után nem a bitek fele, hanem p_Z^2 + (1-p_Z)^2 része marad meg.
%   A két bázis szerepe különbözik:
%     Z-bázis: ebből lesz a kulcs (minden Z-bit a hibajavításra megy)
%     X-bázis: minden bitje teszt, a hibaaránya becsli a Z kulcs fázishibáját
%
%   Kapcsoló (efficient):
%     1: efficient BB84, a fenti módon
%     0: normál BB84: p_Z = 0.5, a siftelt bitek véletlen v_pe része (vegyesen Z és X)
%        a teszt, a kulcs a maradék, mindkét bázisból
%
%   Támadás (tamadas):
%     0: nincs támadás
%     1: intercept-resend (elfog és továbbküld): Eve közvetlenül Alice után az elküldött
%        pulzusok p_ir részét elfogja, p_Z_eve valószínűséggel Z-ben, különben X-ben
%        megméri (ideális detektorral), és a mért állapotban, ugyanannyi fotonnal
%        továbbküldi Bobnak. Jó bázisban Alice bitjét méri (a bázisok bejelentése után azt
%        is tudja, hogy ez biztos), rossz bázisban véletlen bitet; ilyenkor Bob eredménye
%        is véletlen, a siftelt bit 1/2 eséllyel hibás. Eve így a QBER-t
%        p_ir * P(rossz bázis) / 2-vel növeli, normál BB84-ben (p_Z_eve = 0.5) p_ir / 4-gyel.
%
%   Romlás (öregedés a futás alatt):
%     A depolarizáció, a bit-flip, a detektor-hatásfok és a sötétzaj-ráta a futás elejétől a
%     végéig lineárisan változhat; a végére a romlás arányában (pl. p_dep = 0.02 és
%     romlas_dep = 0.2 esetén a végén 0.024). A hatásfok és a sötétzaj romlása
%     detektoronként (D0, D1) külön állítható. A foton klikk-valószínűségeit (P0, P1) ilyenkor
%     romlas_lepes pulzusonként újraszámolja (foton_tabla, a fájl végén), a sötétzajt
%     inhomogén Poisson-folyamatként sorsolja. A QBER időbeli alakulását n_szak egyenlő
%     szakaszra bontva is kiírja.

clear; clc; rng('shuffle');

%% Paraméterek
f_rep        = 1e6;     % órajel [Hz]
T_sim        = 10;       % szimulált idő [s]
chunk_pulses = 1e6;     % egy blokk mérete (memória/sebesség tradeoff)
efficient    = 1;       % 1: efficient BB84 (Z a kulcs, X a teszt) | 0: normál BB84 (vegyes minta)
p_Z          = 0.9;     % P(Z bázis) Alice-nál és Bobnál is, csak az efficient BB84-ben
if ~efficient, p_Z = 0.5; end   %#ok<UNRCH> a normál BB84 szimmetrikus bázisválasztással
forras       = 0;       % fotonforrás: 0 = csillapított lézer | 1 = ideális egyfoton-forrás
mu           = 0.1;     % átlagos fotonszám pulzusonként (csak a csillapított lézernél, Poisson-eloszlás)
assert(any(forras == [0 1]), 'A forras értéke 0 (csillapított lézer) vagy 1 (ideális egyfoton-forrás) lehet.');

% A fotonszám eloszlása: P(n=0), P(n=1), P(n>=2)
if forras == 1
    p_n = [0, 1, 0];    % ideális egyfoton-forrás: mindig pontosan 1 foton
else
    p_n = [exp(-mu), mu*exp(-mu), 1 - exp(-mu)*(1 + mu)];
end

%% Támadás (Eve) — paraméter
tamadas      = 0;       % 0: nincs támadás | 1: intercept-resend (elfog, megmér, továbbküld)
p_ir         = 0.2;     % intercept-resend: az elküldött pulzusok ekkora részét fogja el és méri meg Eve
p_Z_eve      = 0.5;     % intercept-resend: P(Eve a Z bázisban mér), különben X-ben
assert(any(tamadas == [0 1]), 'A tamadas értéke 0 (nincs támadás) vagy 1 (intercept-resend) lehet.');

dt       = 1 / f_rep;   % pulzusperiódus [s]
N_total  = round(T_sim * f_rep);
N_chunks = ceil(N_total / chunk_pulses);

%% Csatorna — paraméter
L             = 20;     % [km]
alpha         = 0.2;    % [dB/km]
transmittance = 10^(-(alpha*L)/10);

p_bf  = 0.02;           % bit-flip valószínűsége
p_dep = 0.03;           % depolarizáció valószínűsége

%% Bob — detektorok — paraméter (D0 = bit 0, D1 = bit 1)
eta_D       = [0.10, 0.10];     % detektor-hatásfok, beérkező fotonok hányad része kattan
lambda_dark = [200, 200];       % sötétszámlálási ráta [Hz], hamis klikkek, ha nincs foton
tau_dead    = 50e-9;            % holtidő [s] (nem bénuló), a detektor egy klikk után tau_dead ideig nem képes új klikket adni, holtidő alatt érkező klikk elveszik
T_gate      = 200e-12;          % detekciós kapu szélessége [s], a pulzus körüli időablak, amikor a detektor képes klikket adni
sigma_jit   = 30e-12;           % időbeli jitter (1 sigma) [s], a klikk időpontja a pulzus közepétől eltérhet
p_ap        = [0.05, 0.05];     % P(egy lavina csapdába ejt egy töltéshordozót)
tau_ap      = 100e-9;           % a csapdázott töltéshordozó élettartama [s]

assert(T_gate <= dt, 'A kapu (T_gate) nem lehet hosszabb a pulzusperiódusnál.');

%% Romlás — paraméter (a futás elejétől a végéig lineárisan)
% A futás f-ed részénél (0 <= f <= 1) az érték:
%   p_dep, p_bf, lambda_dark:  kezdőérték * (1 + romlás * f)   (nő)
%   eta_D:                     kezdőérték * (1 - romlás * f)   (csökken)
% A futás végén tehát pl. p_dep * (1 + romlas_dep). 0: nincs romlás.
% A detektorok romlása detektoronként külön állítható: [D0, D1], mint az eta_D.
romlas_dep   = 0;       % a depolarizáció növekedése a futás végére (0.2 = +20%)
romlas_bf    = 0;       % a bit-flip növekedése a futás végére
romlas_eta   = [0, 0];  % a detektor-hatásfok csökkenése a futás végére (0.2 = -20%), D0, D1
romlas_dark  = [0, 0];  % a sötétszámlálási ráta növekedése a futás végére, D0, D1
romlas_lepes = 1e4;     % ennyi pulzusonként számolja újra a foton klikk-valószínűségeit
van_romlas   = any([romlas_dep, romlas_bf, romlas_eta, romlas_dark] ~= 0);
assert(min([romlas_dep, romlas_bf, romlas_eta, romlas_dark]) >= 0 && all(romlas_eta <= 1), ...
    'A romlás nem lehet negatív, és a hatásfok legfeljebb 100%-kal csökkenhet.');
assert(p_dep*(1 + romlas_dep) <= 1 && p_bf*(1 + romlas_bf) <= 1, ...
    'A romlás után a depolarizáció és a bit-flip valószínűsége sem lehet 1-nél nagyobb.');

%% Utófeldolgozás — paraméter
v_pe    = 0.5;          % normál BB84: a paraméterbecslésre feláldozott hányad (előadás: BB84-nél a fele)
Q_tol   = 0.11;         % QBER-küszöb: e fölött a protokoll leáll (efficient: az X-teszt QBER-jére)
eps_pe  = 1e-10;        % P(a kulcsbitek hibaaránya meghaladja a becsült felső korlátot)
n_frame = 1e4;          % a Cascade egy frame-jének hossza [bit]
n_pass  = 4;            % Cascade körök száma
t_conf  = 64;           % a megerősítő hash hossza [bit]

%% Állapotok (Alice)
ket0 = [1; 0];
ket1 = [0; 1];
ketP = (ket0 + ket1) / sqrt(2);
ketM = (ket0 - ket1) / sqrt(2);
kets  = [ket0, ket1, ketP, ketM];   % állapotindex: s = 2*bázis + bit + 1, matlab indexelés miatt
nevek = {'|0>', '|1>', '|+>', '|->'};


% Sűrűségmátrixok: rho(:,:,s) = |psi_j><psi_j|, j = 1..4
rho = zeros(2, 2, 4);
for j = 1:4
    rho(:,:,j) = kets(:,j) * kets(:,j)';
end

%% Mérés (Bob)
% Projektorok: Pi(:,:,kimenet,bázis); kimenet 1 = D0 (bit 0), 2 = D1 (bit 1)
%                                     bázis   1 = Z,          2 = X
%                                     Z: |0><0|, |1><1|; X: |+><+|, |-><-|
Pi = zeros(2, 2, 2, 2);
Pi(:,:,1,1) = rho(:,:,1);  Pi(:,:,2,1) = rho(:,:,2);
Pi(:,:,1,2) = rho(:,:,3);  Pi(:,:,2,2) = rho(:,:,4);

% Nem ideális detektorok: POVM-elemek E(:,:,kimenet,bázis)
%   E_k = eta_k * Pi_k                    detektor-hatásfok
% Pi_0 + Pi_1 = I, de E_0 + E_1 < I: a maradék I - E_0 - E_1 a "nincs jelklikk"
% A csillapítás nem itt van, hanem a csatornában (K = sqrt(T) * I), így
%   P(D_k) = Tr(E_k * rho_B) = T * eta_k * Tr(Pi_k * rho)
E = zeros(2, 2, 2, 2);
for b = 1:2
    E(:,:,1,b) = eta_D(1) * Pi(:,:,1,b);
    E(:,:,2,b) = eta_D(2) * Pi(:,:,2,b);
end

%% Csatorna (Kraus-operátorok)
% Csillapítás: a foton T valószínűséggel jut át, a polarizációja nem változik
% sum_k K_k' K_k = T * I < I
% Tr(rho_B) = T a megérkezés valószínűsége, a hiányzó 1 - T az elveszett foton
% (A detektor-hatásfok a POVM-ben van: E_k = eta_k * Pi_k.)
%             depolarizáció: rho -> (1-p) rho + p/3 (X rho X + Y rho Y + Z rho Z)
%             bit-flip:      rho -> (1-p) rho + p X rho X
%             csillapítás:   rho -> T rho
I2 = eye(2);
X  = [0 1; 1 0];                    % Pauli-mátrixok
Y  = [0 -1i; 1i 0];
Z  = [1 0; 0 -1];

% Depolarizáció:  rho -> (1-p) rho + p/3 (X rho X + Y rho Y + Z rho Z)
K_dep  = {sqrt(1 - p_dep) * I2, sqrt(p_dep/3) * X, sqrt(p_dep/3) * Y, sqrt(p_dep/3) * Z};
% Bit-flip:       rho -> (1-p) rho + p X rho X
K_bf   = {sqrt(1 - p_bf) * I2, sqrt(p_bf) * X};
% Csillapítás:    rho -> T rho   (nyomcsökkentő: Tr(rho_B) = T a megérkezés valószínűsége)
K_loss = {sqrt(transmittance) * I2};

% Egymás utáni csatornák: a Kraus-operátorok minden párosításának szorzata,
% itt 4 x 2 x 1 = 8 operátor. A jobb szélső hat először (depolarizáció ->
% bit-flip -> csillapítás); ezek a csatornák felcserélhetők
K = {};
for a1 = 1:numel(K_loss)
    for a2 = 1:numel(K_bf)
        for a3 = 1:numel(K_dep)
            K{end+1} = K_loss{a1} * K_bf{a2} * K_dep{a3}; %#ok<SAGROW>
        end
    end
end

% a komment a SAGROW-val azt csinálja, hogy a MATLAB nem figyelmeztet, hogy a K tömb mérete változik a ciklusban, és emiatt lassabb lehet a kód

% Ellenőrzés: sum_k K_k' K_k = T * I  (a zaj nyomtartó, csak a csillapítás csökkenti)
% ha sajátérték > 1, akkor a csatorna nem nyomtartó, a QBER > 50% lesz
KK = zeros(2);
for k = 1:numel(K)
    KK = KK + K{k}' * K{k};
end

rho_B = zeros(2, 2, 4);
for j = 1:4
    for k = 1:numel(K)
        rho_B(:,:,j) = rho_B(:,:,j) + K{k} * rho(:,:,j) * K{k}';
    end
end

%% Táblázat: P0(s, b) = Tr(E_0^b * rho_B^s),  P1(s, b) = Tr(E_1^b * rho_B^s)
% A csatorna és Bob mérése minden pulzusra ugyanaz, ezért a 4 állapot x 2 bázis
% valószínűségét elég egyszer kiszámolni, a ciklusban csak kiolvassuk
% Ez EGY foton sorsa: P0 eséllyel a D0-t, P1 eséllyel a D1-et éri el, a maradék elvész.
% A pulzus több fotonja ezt egymástól függetlenül "sorsolja" (fő ciklus).
% A sötétzaj és a holtidő a detektor-részben jön
% P0 + P1 = T < 1, ezért a D1 valószínűségét is külön kell tárolni
P0 = zeros(4, 2);
P1 = zeros(4, 2);
for j = 1:4
    for b = 1:2
        P0(j,b) = real(trace(E(:,:,1,b) * rho_B(:,:,j))); % számitásnál kerekítési hiba miatt kis képzetes rész lehet, ezért real() függvény
        P1(j,b) = real(trace(E(:,:,2,b) * rho_B(:,:,j)));
    end
end
% A romló paraméterekhez a fájl végi foton_tabla ugyanezt számolja; a kezdőértékekkel
% ugyanazt a táblázatot kell adnia
[P0_ell, P1_ell] = foton_tabla(rho, Pi, transmittance, p_dep, p_bf, eta_D);
assert(max(abs([P0_ell - P0, P1_ell - P1]), [], 'all') < 1e-12, 'A foton_tabla eltér a fenti táblázattól.');

fprintf('Csatorna: L = %g km, alpha = %g dB/km -> transmittance = %.3g (%.1f dB)\n', ...
    L, alpha, transmittance, alpha*L);
fprintf('Zaj: bit-flip p = %g, depolarizáció p = %g | %d Kraus-operátor, sum K''K = %.4g * I\n', ...
    p_bf, p_dep, numel(K), real(KK(1,1)));
fprintf('Detektorok: eta = [%g %g], sötét = [%g %g] Hz, holtidő = %g ns, kapu = %g ps, jitter = %g ps\n', ...
    eta_D, lambda_dark, tau_dead*1e9, T_gate*1e12, sigma_jit*1e12);
fprintf('Afterpulse: p_ap = [%g %g], tau_ap = %g ns\n', p_ap, tau_ap*1e9);
if forras == 1
    fprintf('Forrás: ideális egyfoton-forrás | minden pulzusban pontosan 1 foton\n');
else
    fprintf('Forrás: csillapított lézer, mu = %g | P(n=0) = %.4g%%, P(n=1) = %.4g%%, P(n>=2) = %.4g%%\n', ...
        mu, 100*p_n(1), 100*p_n(2), 100*p_n(3));
end
if tamadas == 1
    fprintf('Támadás: intercept-resend | Eve a pulzusok %g%%-át fogja el, P(Z) = %g, P(X) = %g\n', ...
        100*p_ir, p_Z_eve, 1 - p_Z_eve);
else
    fprintf('Támadás: nincs\n');
end
if van_romlas
    fprintf(['Romlás a futás végére (lineárisan): p_dep %g -> %g, p_bf %g -> %g, eta [%g %g] -> [%g %g], ' ...
        'sötét [%g %g] -> [%g %g] Hz\n'], p_dep, p_dep*(1 + romlas_dep), p_bf, p_bf*(1 + romlas_bf), ...
        eta_D, eta_D.*(1 - romlas_eta), lambda_dark, lambda_dark.*(1 + romlas_dark));
else
    fprintf('Romlás: nincs\n');
end
fprintf('\nJelklikk-valószínűségek fotononként (a futás elején):\n');
fprintf('Állapot | Tr(rho_B)  | Z: P(D0)   Z: P(D1)   X: P(D0)   X: P(D1)\n');
for j = 1:4
    fprintf('  %s   | %.3g  | %.3g  %.3g  %.3g  %.3g\n', nevek{j}, ...
        real(trace(rho_B(:,:,j))), P0(j,1), P1(j,1), P0(j,2), P1(j,2));
end

%% Akkumulátorok
% A sifting és QBER számításához
% tot_detected: összes detektált bit
% tot_sifted: összes siftelt bit
% tot_errors: összes siftelt bitből hány hibás
% tot_n0: összes siftelt bitből hány 0
tot_detected = 0; tot_sifted = 0; tot_errors = 0; tot_n0 = 0;
tot_sifted_b = [0 0];               % siftelt bitek bázisonként (Z, X)
tot_errors_b = [0 0];               % hibák bázisonként (Z, X)
tot_double   = 0;                   % dupla klikkek (eldobva)
tot_src      = zeros(2, 3);         % detektor x forrás (1 = jel, 2 = sötét, 3 = afterpulse)
tot_nph      = [0 0 0];             % pulzusok fotonszám szerint: n = 0, n = 1, n >= 2
tot_det_multi  = 0;                 % detektált pulzusok, amelyekben n >= 2 foton volt
tot_sift_multi = 0;                 % ugyanez a siftelt bitekre (Alice és Bob ezt nem látja)
tot_eve      = 0;                   % Eve által elfogott pulzusok
tot_eve_b    = [0 0];               % siftelt bitek bázisonként, amelyeket Eve biztosan ismer
key_ev       = cell(1, N_chunks);   % a siftelt bitekre: ismeri-e Eve (csak a szimuláció látja)
n_szak       = 10;                  % a futás ennyi egyenlő időszakaszára számolja a QBER-t is
tot_sifted_sz = zeros(n_szak, 2);   % siftelt bitek szakaszonként és bázisonként (Z, X)
tot_errors_sz = zeros(n_szak, 2);   % hibák szakaszonként és bázisonként
T_total      = N_total * dt;        % a teljes futás ideje [s] (a romláshoz)
last_click   = [-inf, -inf];        % holtidő-állapot: utolsó klikk abszolút ideje
ap_pending   = {zeros(1,0), zeros(1,0)};   % függő felszabadulások abszolút ideje detektoronként
key_a        = cell(1, N_chunks);   % Alice és Bob siftelt kulcsa chunkonként
key_b        = cell(1, N_chunks);
key_bz       = cell(1, N_chunks);   % a siftelt bitek bázisa chunkonként (0 = Z, 1 = X)

fprintf('\nIndulás: %d pulzus (%g s @ %g GHz), %d chunk\n', ...
    N_total, T_sim, f_rep/1e9, N_chunks);
tic;
%% Fő ciklus
for c = 1:N_chunks
    % ---- Chunk mérete -----
    % Az utolsó chunk lehet rövidebb, ha N_total nem osztható chunk_pulses-szal
    % Egy blokkopn belül minen vektorosan fut
    N       = min(chunk_pulses, N_total - (c-1)*chunk_pulses);
    t0      = (c-1) * chunk_pulses * dt;    % a chunk abszolút kezdőideje
    T_chunk = N * dt;

    % ----- Alice -----
    % Alice véletlen bitjei és bázisai
    alice_bits  = randi([0 1], 1, N);
    alice_bases = double(rand(1, N) >= p_Z);    % 0 = Z (p_Z valószínűséggel), 1 = X
    j_idx       = 2*alice_bases + alice_bits + 1;

    % ----- Forrás -----
    % Csillapított lézer: a pulzus fotonszáma Poisson(mu) eloszlású, mu = 0.1-nél kb. 90% üres,
    % 9% egyfotonos, 0.5% többfotonos. Ideális egyfoton-forrás: minden pulzusban 1 foton.
    % Minden foton Alice állapotában van.
    if forras == 1
        n_ph = ones(1, N);
    else
        n_ph = poissrnd(mu, 1, N);
    end
    tot_nph = tot_nph + [nnz(n_ph == 0), nnz(n_ph == 1), nnz(n_ph >= 2)];

    % ----- Eve: intercept-resend -----
    % Eve közvetlenül Alice után p_ir eséllyel elfogja a pulzust, véletlen bázisban (Z: p_Z_eve
    % eséllyel) ideális detektorral megméri, és a mért állapotban, ugyanannyi fotonnal
    % továbbküldi. Jó bázisban Alice bitjét méri (minden foton ugyanazt adja), rossz bázisban
    % véletlen bitet. Az üres pulzusban (n = 0) nincs mit mérni, és nincs mit továbbküldeni.
    s_idx   = j_idx;                            % a csatornába induló állapot indexe
    eve_tud = false(1, N);                      % Eve biztosan ismeri-e Alice bitjét
    if tamadas == 1
        eve_int   = rand(1, N) < p_ir;              % elfogott pulzusok
        eve_bases = double(rand(1, N) >= p_Z_eve);  % Eve bázisa: 0 = Z, 1 = X
        eve_bits  = alice_bits;                     % jó bázisban Alice bitje
        rossz     = eve_int & (eve_bases ~= alice_bases);
        eve_bits(rossz) = randi([0 1], 1, nnz(rossz));                    % rossz bázisban véletlen
        s_idx(eve_int)  = 2*eve_bases(eve_int) + eve_bits(eve_int) + 1;   % a továbbküldött állapot
        eve_tud   = eve_int & ~rossz & n_ph > 0;    % a bázisok bejelentése után tudja, melyik biztos
        tot_eve   = tot_eve + nnz(eve_int);
    end

    % ----- Bob: bázis + jelklikk -----
    % A csatornán az az állapot halad át, amelyik elindult: Alice-é, vagy amit Eve továbbküldött
    bob_bases = double(rand(1, N) >= p_Z);      % Bob is p_Z valószínűséggel mér Z-ben
    index = s_idx + 4*bob_bases;                  % lineáris index: = (s_idx, bob_bases+1)
    if van_romlas
        % Romlás: romlas_lepes pulzusonként a lépés közepén érvényes paraméterekkel
        % számolt táblázat. P0r(:,:,lp) az lp-edik lépésé, a lineáris index lépésenként 8-cal nő.
        n_lep = ceil(N / romlas_lepes);
        P0r   = zeros(4, 2, n_lep);
        P1r   = zeros(4, 2, n_lep);
        for lp = 1:n_lep
            f = min(((c-1)*chunk_pulses + (lp - 0.5)*romlas_lepes) / N_total, 1);   % a futás hányad része
            [P0r(:,:,lp), P1r(:,:,lp)] = foton_tabla(rho, Pi, transmittance, ...
                p_dep*(1 + romlas_dep*f), p_bf*(1 + romlas_bf*f), eta_D.*(1 - romlas_eta*f));
        end
        lep = ceil((1:N) / romlas_lepes);         % a pulzus melyik lépésbe esik
        p0  = P0r(index + 8*(lep - 1));
        p1  = P1r(index + 8*(lep - 1));
    else
        p0  = P0(index);                          % p0 = P0(s_idx + 4*bob_bases)
        p1  = P1(index);                          % p1 = P1(s_idx + 4*bob_bases)
    end

    % Fotononként három kimenet: D0 (p0), D1 (p1), elvész (1 - p0 - p1), egymástól
    % függetlenül. Az n foton közül a D0-t elérők száma k0 ~ Bin(n, p0), a maradék
    % n - k0 közül a D1-et elérők száma k1 ~ Bin(n - k0, p1 / (1 - p0)) (multinomiális).
    k0 = binornd(n_ph, p0);
    k1 = binornd(n_ph - k0, p1 ./ (1 - p0));
    % Küszöbdetektor: legalább egy foton -> jelklikk (a fotonok számát nem látja)
    sig_idx = {find(k0 > 0), find(k1 > 0)};
    % pulzusindexek D0-ra, D1-re. A detektor-hatások miatt ezek egy része elveszhet, és sötétklikkek is hozzáadódhatnak

    % ----- Detektorok: jitter, sötétzaj, kapuzás, holtidő, afterpulse -----
    pulse_clicks = false(2, N);                 % kattant-e D0/D1 a k-adik pulzus kapujában
    for d = 1:2
        % jel: a k-adik pulzus a periódus közepén, (k - 1/2)*dt-kor érkezik, + jitter
        t_sig  = (sig_idx{d} - 0.5) * dt + sigma_jit * randn(1, numel(sig_idx{d}));
        % sötétzaj: Poisson-folyamat a teljes chunkra (a kapun kívül is):
        % a darabszám Poisson-eloszlású, az időpontok egyenletesen szórnak
        % itt kell a Statistics and Machine Learning Toolbox, a poissrnd() függvény miatt
        if romlas_dark(d) > 0
            % a ráta lineárisan nő: a chunk végi (legnagyobb) rátával sorsol, majd minden
            % eseményt lambda(t) / lambda_max eséllyel megtart (inhomogén Poisson-folyamat)
            lam_max = lambda_dark(d) * (1 + romlas_dark(d) * (t0 + T_chunk) / T_total);
            N_dark  = poissrnd(lam_max * T_chunk);
            t_dark  = T_chunk * rand(1, N_dark);
            lam_t   = lambda_dark(d) * (1 + romlas_dark(d) * (t0 + t_dark) / T_total);
            t_dark  = t_dark(rand(1, N_dark) < lam_t / lam_max);
        else
            N_dark = poissrnd(lambda_dark(d) * T_chunk);
            t_dark = T_chunk * rand(1, N_dark);
        end

        % a jel és sötétzaj időpontjait egyesítjük, és sorba rendezzük
        % a forrás típusát is tároljuk (1 = jel, 2 = sötét)
        t   = [t_sig, t_dark];
        src = [ones(1, numel(t_sig)), 2*ones(1, numel(t_dark))];

        % kapuzás: csak a pulzusidő körüli T_gate ablakba eső esemény számít
        k = round(t/dt + 0.5);                  % a legközelebbi pulzus indexe
        in_gate = k >= 1 & k <= N & abs(t - (k - 0.5)*dt) <= T_gate/2; % az esemény a k-adik pulzus ablakában van-e
        t = t(in_gate);  src = src(in_gate);  k = k(in_gate); % csak a kapun belüli események maradnak

        % sorba rendezzük az eseményeket idő szerint, hogy a holtidőt alkalmazhassuk
        [t, ord] = sort(t);
        src = src(ord);  k = k(ord);

        % holtidő + afterpulse: egy klikk után tau_dead ideig a detektor vak.
        % előző klikk ideje: last_click(d), a chunkon belüli idő: last_click(d) - t0
        % Időrendben kell haladni, mert minden elfogadott klikk új afterpulse-t 
        % indíthat, és az afterpulse is klikk: holtidőt és újabb afterpulse-t okoz
        % A holtidő-állapot és a függő felszabadulások a chunkok közt is megmaradnak
        n      = numel(t);                      % összes jel/sötét esemény a chunkban
        keep   = false(1, n);                   % melyik jel/sötét esemény marad meg (nem esik holtidőbe)
        t_ap   = zeros(1, 0);                   % elfogadott afterpulse-ok ideje
        last_t = last_click(d) - t0;            % abszolút -> chunkon belüli idő
        pend   = ap_pending{d} - t0;            % függő felszabadulások, növekvő sorrendben
        i = 1;

        % addig fut, amíg van jel/sötét esemény, vagy van függő afterpulse, amely a chunkban esik
        while i <= n || (~isempty(pend) && pend(1) <= T_chunk)
            % a következő esemény: a jel/sötét lista vagy a függő afterpulse, amelyik korábbi
            is_ap = ~isempty(pend) && (i > n || pend(1) < t(i));

            % ha van függő afterpulse, és vagy elfogyott a t lista (i > n), vagy a függő afterpulse korábbi, mint a következő jel/sötét esemény.
            % akkor a következő esemény az afterpulse, különben a következő jel/sötét esemény
            if is_ap
                t_e = pend(1);
                pend(1) = [];
            else
                t_e = t(i);
            end
            % t_e a következő esemény ideje (chunkon belül)



            if t_e - last_t >= tau_dead % tau_dead ideig nem észlelhet klikket
                last_t = t_e;
                if is_ap
                    t_ap(end+1) = t_e; %#ok<SAGROW>
                else
                    keep(i) = true; % a klikket megtartjuk, ha a holtidőn kívül van
                end
                % A lavina p_ap eséllyel csapdába ejt egy töltéshordozót. Ez csak
                % akkor okoz klikket, ha a holtidő után, egy ablakon belül szabadul fel.
                if rand < p_ap(d)
                    delay = -tau_ap * log(rand);        % Exp(tau_ap) eloszlású
                    t_rel = t_e + delay;
                    if delay >= tau_dead && abs(mod(t_rel, dt) - dt/2) <= T_gate/2
                        pend = sort([pend, t_rel]); % a függő afterpulse-ok listájába kerül, növekvő sorrendben
                    end
                end
            end

            % A holtidő miatt a következő jel/sötét esemény indexe csak akkor nő, ha a következő esemény nem afterpulse volt.
            % Ha az afterpulse volt a következő esemény, akkor i nem változik, és a while ciklusban újra ellenőrizzük a következő jel/sötét eseményt
            if ~is_ap
                i = i + 1;
            end
        end
        % A chunk végén a holtidő-állapot és a függő afterpulse-ok megmaradnak a következő chunkra
        last_click(d) = t0 + last_t;
        ap_pending{d} = pend + t0;

        % pulzusok kattantak-e a detektoron (jel vagy sötét), és a forrás típusát is számoljuk
        % tot_src(d,1) = jelkikkek száma, tot_src(d,2) = sötétklikkek száma, tot_src(d,3) = afterpulse-ok száma
        pulse_clicks(d, [k(keep), round(t_ap/dt + 0.5)]) = true;
        tot_src(d,:) = tot_src(d,:) + [nnz(src(keep) == 1), nnz(src(keep) == 2), numel(t_ap)];
    end

    % ----- Bob bitje -----
    %   csak D0 -> 0 | csak D1 -> 1 | egyik sem -> -1
    %   mindkettő (dupla klikk) -> a bitet eldobjuk (-1 marad), de számon tartjuk
    c0 = pulse_clicks(1,:);
    c1 = pulse_clicks(2,:);
    bob_bits = -ones(1, N);
    bob_bits( c0 & ~c1) = 0;
    bob_bits(~c0 &  c1) = 1;
    both = c0 & c1;
    detected = (bob_bits >= 0);                 % csak az egy klikkes pulzusok

    % ----- Sifting -----
    % Bob nyilvánosan bejelenti, hol volt klikk és milyen bázisban mért;
    % csak a detektált ÉS egyező bázisú pulzusok maradnak.
    sift = detected & (alice_bases == bob_bases);
    tot_detected    = tot_detected + nnz(detected);
    tot_double      = tot_double + nnz(both);
    tot_sifted   = tot_sifted + nnz(sift);
    tot_errors   = tot_errors + nnz(alice_bits(sift) ~= bob_bits(sift));
    tot_n0       = tot_n0 + nnz(bob_bits(sift) == 0);
    key_a{c}     = alice_bits(sift) == 1;
    key_b{c}     = bob_bits(sift) == 1;
    key_bz{c}    = alice_bases(sift);       % a bázisok nyilvánosak (a siftelésnél bejelentik)
    key_ev{c}    = eve_tud(sift);           % ezeket a siftelt biteket Eve biztosan ismeri
    % hány detekció / siftelt bit jött többfotonos pulzusból (csak a szimuláció látja)
    tot_det_multi  = tot_det_multi  + nnz(detected & n_ph >= 2);
    tot_sift_multi = tot_sift_multi + nnz(sift & n_ph >= 2);

    % bázisonként is: a bit-flip csak a Z bázisban okoz hibát
    % szakaszonként is (a futás n_szak egyenlő része), a QBER időbeli alakulásához
    sz = min(n_szak, ceil(((c-1)*chunk_pulses + (1:N)) / N_total * n_szak));   % a pulzus szakasza
    for b = 1:2
        sb = sift & (bob_bases == b-1);
        tot_sifted_b(b) = tot_sifted_b(b) + nnz(sb);
        tot_errors_b(b) = tot_errors_b(b) + nnz(alice_bits(sb) ~= bob_bits(sb));
        tot_eve_b(b)    = tot_eve_b(b) + nnz(sb & eve_tud);
        hb = sb & (alice_bits ~= bob_bits);
        tot_sifted_sz(:,b) = tot_sifted_sz(:,b) + accumarray(sz(sb)', 1, [n_szak 1]);
        tot_errors_sz(:,b) = tot_errors_sz(:,b) + accumarray(sz(hb)', 1, [n_szak 1]);
    end

    if mod(c, max(1, round(N_chunks/10))) == 0 || c == N_chunks
        fprintf('  chunk %d/%d (%.0f%%) | eltelt %.1f s\n', c, N_chunks, 100*c/N_chunks, toc);
    end
end

%% Eredmények
QBER   = tot_errors / max(tot_sifted, 1);
QBER_b = tot_errors_b ./ max(tot_sifted_b, 1);

% Várt értékek holtidő nélkül
% Csillapított lézer: a pulzus fotonjai egymástól függetlenül érik el a D0-t (P0) vagy a
% D1-et (P1), ezért a D0-hoz érő fotonok száma Poisson(mu*P0), a D1-hez érőké
% Poisson(mu*P1), és a kettő független: P(a D0-t legalább egy foton eléri) = 1 - exp(-mu*P0).
% Ideális egyfoton-forrás: az egyetlen foton P0 eséllyel a D0-t, P1 eséllyel a D1-et éri
% el; a kettő kizárja egymást, ezért a jelből nem lehet dupla klikk.
% Romlásnál a paraméterek időben változnak: a várt értékeket a futás n_szak egyenlő
% szakaszára számolja, a szakasz közepén érvényes paraméterekkel, majd átlagolja.
% Romlás nélkül minden szakasz ugyanaz.
% W(j,b): P(Alice állapota j és Bob bázisa b)
W      = [p_Z/2; p_Z/2; (1-p_Z)/2; (1-p_Z)/2] * [p_Z, 1-p_Z];
% Eve (intercept-resend): A(j,e) = P(a csatornába e állapot indul | Alice j-t küldte).
% Elfogás nélkül e = j; elfogáskor jó bázisban e = j, rossz bázisban a másik bázis két
% állapota 1/2-1/2 eséllyel. Eve ugyanannyi fotont küld tovább, ezért egy állapot x bázis
% táblázat (pl. a pulzus klikk-valószínűsége) Alice állapotára nézve A * táblázat.
A = eye(4);                                      % nincs támadás: e = j
if tamadas == 1
    zE = p_Z_eve;  xE = 1 - p_Z_eve;
    M  = [zE,   0,    xE/2, xE/2                 % |0>: Z-ben mérve |0>, X-ben |+> vagy |->
          0,    zE,   xE/2, xE/2                 % |1>
          zE/2, zE/2, xE,   0                    % |+>: X-ben mérve |+>, Z-ben |0> vagy |1>
          zE/2, zE/2, 0,    xE];                 % |->
    A  = (1 - p_ir) * eye(4) + p_ir * M;
end
% Eve rossz bázisú méréseinél Bob eredménye véletlen (a csatorna zaja ezen nem változtat),
% a siftelt bit 1/2 eséllyel hibás; jó bázisnál Alice állapotát küldi tovább, ott marad a
% csatorna hibája. r_b = P(Eve elfogta és rossz bázisban mérte | a siftelt bit b bázisú)
r_b = (tamadas == 1) * p_ir * [1 - p_Z_eve, p_Z_eve];
eve_tud_v_b = (tamadas == 1) * p_ir * [p_Z_eve, 1 - p_Z_eve];   % várt: a siftelt bitek ennyiedét ismeri Eve
p_jit  = erf(T_gate / (2*sqrt(2)*sigma_jit));    % a jitter után a kapuban marad (sigma_jit = 0: 1)

p_sig_sz   = zeros(n_szak, 1);                   % egy klikkes jelklikk / pulzus, szakaszonként
p_dbl_sz   = zeros(n_szak, 1);                   % dupla jelklikk / pulzus
p_multi_sz = zeros(n_szak, 1);                   % többfotonos pulzusból jött detekció / pulzus
p_dark_sz  = zeros(n_szak, 2);                   % sötétklikk / pulzus, detektoronként
e_b_sz     = zeros(n_szak, 2);                   % a siftelt bit hibája bázisonként (zaj + Eve)
for k = 1:n_szak
    f  = (k - 0.5) / n_szak * van_romlas;        % a szakasz közepe a futás arányában (romlás nélkül 0)
    pd = p_dep * (1 + romlas_dep*f);
    pb = p_bf  * (1 + romlas_bf*f);
    if van_romlas
        [P0k, P1k] = foton_tabla(rho, Pi, transmittance, pd, pb, eta_D.*(1 - romlas_eta*f));
    else
        P0k = P0;  P1k = P1;
    end
    if forras == 1
        p_egy = P0k + P1k;                       % egy klikk a jelből (állapot x bázis)
        p_ket = zeros(4, 2);                     % dupla klikk a jelből
    else
        pc0   = 1 - exp(-mu*P0k);                % állapot x bázis táblázat, mint a P0
        pc1   = 1 - exp(-mu*P1k);
        p_egy = pc0.*(1-pc1) + pc1.*(1-pc0);
        p_ket = pc0 .* pc1;
    end
    p_sig_sz(k) = p_jit * sum(W .* (A * p_egy), 'all');
    p_dbl_sz(k) = p_jit^2 * sum(W .* (A * p_ket), 'all');
    % Többfotonos pulzusból jött (egy klikkes) detekció a lézernél: az egy klikkes jeldetekciók
    % közül azok, amelyek nem egyfotonos pulzusból jöttek. Egy foton s = T*eta eséllyel
    % detektálódik, a jitter után p_jit eséllyel marad a kapuban, és csak egy detektort érhet
    % el, ezért P(n = 1 és detektálás) = mu*exp(-mu) * p_jit * s. (A dupla klikkes, eldobott
    % pulzusok így nem számítanak bele, ahogy a mért arányba sem.)
    s_det = sum(W .* (A * (P0k + P1k)), 'all');  % egy foton detektálásának esélye (= T * eta)
    if forras == 0
        p_multi_sz(k) = p_sig_sz(k) - mu*exp(-mu) * p_jit * s_det;
    end                                          % egyfoton-forrásnál nincs többfotonos pulzus
    p_dark_sz(k,:) = lambda_dark .* (1 + romlas_dark*f) * T_gate;
    % a csatorna-zaj hibája egyező bázisnál:
    q   = 2*pd/3;                                % depolarizáció: X és Y fordít Z-ben, Y és Z fordít X-ben
    e_b = [pb*(1-q) + (1-pb)*q, q];              % Z: a bit-flip VAGY a depolarizáció fordít (mindkettő = nincs hiba)
                                                 % X: a bit-flip nem hat (|+>, |-> az X sajátállapotai)
    e_b_sz(k,:) = (1 - r_b) .* e_b + r_b / 2;    % Eve rossz bázisú méréseinél 1/2
end
p_sig     = mean(p_sig_sz);                      % időátlagok
p_dbl     = mean(p_dbl_sz);
p_dark    = mean(p_dark_sz, 1);
p_prim_sz = p_sig_sz + 2*mean(p_dark_sz, 2);     % elsődleges (jel + sötét) klikk / pulzus
p_prim    = mean(p_prim_sz);
f_multi_v = sum(p_multi_sz) / max(sum(p_prim_sz), eps);   % a detekciók ekkora része többfotonos
R_tau  = f_rep * (p_prim/2) * tau_dead;          % klikkráta * holtidő, detektoronként

% Afterpulse / klikk: a felszabadulás a holtidő után, egy kapuba esik
% (a klikket a kapu közepére véve; telítésnél a detektor gyakran vak, ezért a mért
% érték kisebb). A láncokkal együtt egy elsődleges klikkre p/(1-p) afterpulse jut.
n_g   = floor(tau_dead/dt) : ceil((tau_dead + 30*tau_ap)/dt);    % a klikk utáni kapuk
lo    = max(n_g*dt - T_gate/2, tau_dead);
hi    = max(n_g*dt + T_gate/2, tau_dead);
p_eff = mean(p_ap) * sum(exp(-lo/tau_ap) - exp(-hi/tau_ap));
a_v   = p_eff / (1 - p_eff);                                     % várt
a_m   = sum(tot_src(:,3)) / max(sum(tot_src(:,1:2), 'all'), 1);  % mért

% Az afterpulse egy másik pulzusnál kattan, ezért a bitje véletlen: a fele hibás.
% Szakaszonként, és a teljes futásra (a szakaszok átlagával):
QBER_v_sz = (e_b_sz .* p_sig_sz + mean(p_dark_sz, 2) + a_m/2*p_prim_sz) ./ ((1 + a_m)*p_prim_sz);
QBER_v_b  = (mean(e_b_sz .* p_sig_sz, 1) + mean(p_dark) + a_m/2*p_prim) / ((1 + a_m)*p_prim);
QBER_sz   = tot_errors_sz ./ max(tot_sifted_sz, 1);   % mért QBER szakaszonként (sor) és bázisonként
p_sift_b = [p_Z^2, (1-p_Z)^2];                   % P(mindketten Z), P(mindketten X)
QBER_v   = sum(p_sift_b .* QBER_v_b) / sum(p_sift_b);   % a bázisok siftelt arányával súlyozva

fprintf('\n--- BB84 (zajos csatorna + detektorok + afterpulse) eredmények ---\n');
fprintf('Szimulált idő: %g s | futásidő: %.1f s\n', N_total/f_rep, toc);
fprintf('Elküldött pulzusok: %d\n', N_total);
fprintf('  fotonszám: n = 0: %d (%.3f%%) | n = 1: %d (%.3f%%) | n >= 2: %d (%.4f%%)  (várt: %.3f / %.3f / %.4f%%)\n', ...
    tot_nph(1), 100*tot_nph(1)/N_total, tot_nph(2), 100*tot_nph(2)/N_total, ...
    tot_nph(3), 100*tot_nph(3)/N_total, 100*p_n);
for d = 1:2
    fprintf('  D%d klikkek: %d  [jel = %d, sötét = %d, afterpulse = %d]\n', d-1, sum(tot_src(d,:)), ...
        tot_src(d,1), tot_src(d,2), tot_src(d,3));
end
fprintf('Afterpulse / elsődleges klikk: %.4f%%  (várt telítés nélkül: %.4f%%)\n', 100*a_m, 100*a_v);
fprintf('Detektált (egy klikkes) pulzusok: %d  (várt holtidő nélkül: %.0f)\n', ...
    tot_detected, N_total*p_prim*(1 + a_v));
fprintf('Dupla klikkek (eldobva): %d  (várt: %.1f; jelből csak többfotonos pulzus adhat ilyet)\n', ...
    tot_double, N_total*p_dbl);
fprintf('Többfotonos pulzusból jött: a detekciók %.3f%%-a (várt: %.3f%%), a siftelt bitek %.3f%%-a\n', ...
    100*tot_det_multi/max(tot_detected, 1), 100*f_multi_v, 100*tot_sift_multi/max(tot_sifted, 1));
fprintf('  R * tau_dead = %.3g detektoronként (ha nem << 1, a holtidő sok klikket elvesz)\n', R_tau);
fprintf('Siftelt kulcs: %d bit | siftelt kulcsráta: %.4g bit/s\n', ...
    tot_sifted, tot_sifted/(N_total/f_rep));
fprintf('  siftelés (p_Z = %g): a detektált bitek %.2f%%-a maradt (várt: %.2f%%) | Z: %d, X: %d\n', ...
    p_Z, 100*tot_sifted/max(tot_detected, 1), 100*sum(p_sift_b), tot_sifted_b(1), tot_sifted_b(2));
fprintf('QBER:   %.4f%%  (várt a mért afterpulse-aránnyal: %.4f%%)\n', 100*QBER, 100*QBER_v);
fprintf('  Z-ben: %.4f%%  (várt: %.4f%%)\n', 100*QBER_b(1), 100*QBER_v_b(1));
fprintf('  X-ben: %.4f%%  (várt: %.4f%%)\n', 100*QBER_b(2), 100*QBER_v_b(2));
if tamadas == 1
    fprintf('Támadás (intercept-resend): Eve %d pulzust fogott el (%.3f%%, beállítva: %g%%)\n', ...
        tot_eve, 100*tot_eve/N_total, 100*p_ir);
    fprintf('  ebből a QBER-többlet a zaj nélkül: Z: +%.3f%%, X: +%.3f%%  (p_ir * P(Eve rossz bázisa) / 2)\n', ...
        100*r_b/2);
    fprintf('  Eve biztosan ismeri a siftelt bitek közül: Z: %.3f%% (várt: %.3f%%), X: %.3f%% (várt: %.3f%%)\n', ...
        100*tot_eve_b(1)/max(tot_sifted_b(1), 1), 100*eve_tud_v_b(1), ...
        100*tot_eve_b(2)/max(tot_sifted_b(2), 1), 100*eve_tud_v_b(2));
end
if van_romlas
    fprintf('QBER időben (a futás %d egyenlő szakasza, zárójelben a várt):\n', n_szak);
    for k = 1:n_szak
        fprintf('  %2d. szakasz: Z %.3f%% (%.3f%%) | X %.3f%% (%.3f%%)  [%d / %d siftelt bit]\n', k, ...
            100*QBER_sz(k,1), 100*QBER_v_sz(k,1), 100*QBER_sz(k,2), 100*QBER_v_sz(k,2), ...
            tot_sifted_sz(k,1), tot_sifted_sz(k,2));
    end
end
fprintf('Bias: P(0) = %.6f\n', tot_n0 / max(tot_sifted, 1));

%% Utófeldolgozás
% A klasszikus csatornát hitelesítettnek tekintjük
fprintf('\n--- Utófeldolgozás ---\n');
tic;
key_a  = [key_a{:}];
key_b  = [key_b{:}];
key_bz = [key_bz{:}];
key_ev = [key_ev{:}];
n_sift = numel(key_a);
isZ    = key_bz == 0;       % a Z-bázisú siftelt bitek: ezekből lesz a kulcs
n_Z    = nnz(isZ);
n_X    = n_sift - n_Z;

if efficient
    % ----- 1. Paraméterbecslés (efficient BB84: a két bázis szerepe különbözik) -----
    % X-bázis: minden siftelt bitjét nyilvánosan összevetik, majd eldobják. A hibaarányuk
    % becsli a Z kulcs fázishibáját: azt a hibaarányt, amelyet a kulcsbiteken X-ben
    % mérve kapnának. Ebből derül ki, mennyit tudhat Eve a kulcsról.
    k_X   = n_X;                                % X tesztbitek száma
    Q_X   = nnz(key_a(~isZ) ~= key_b(~isZ)) / max(k_X, 1);  % az X-teszt QBER-je
    % Z-bázis: ez a kulcs, minden Z-bit a hibajavításra megy (nincs külön Z-minta)
    ka    = key_a(isZ);                         % a kulcsbitek (Alice)
    kb    = key_b(isZ);                         % a kulcsbitek (Bob)
    kev   = key_ev(isZ);                        % ezeket a kulcsbiteket Eve biztosan ismeri
    n_pp  = numel(ka);                          % utófeldolgozásra maradó bitek száma
    k_pe  = k_X;                                % összes feláldozott (nyilvánosan összevetett) bit
    if k_X == 0 || n_pp == 0                    % nincs X-teszt vagy nem maradt kulcsbit
        fprintf('Túl kevés a siftelt bit (Z: %d, X: %d), nincs kulcs.\n', n_Z, n_X);
        return;
    end

    % Serfling-egyenlőtlenség: a bázist véletlenül választják, ezért az X tesztbitek a
    % k_X + n_pp bit véletlen részhalmaza, és a kulcsbitek fázishibájára
    % P(e_ph >= Q_X + beta) <= eps_pe. Kevés X-bit (nagy p_Z) -> nagy beta.
    beta = sqrt((n_pp + k_X) * (k_X + 1) * log(1/eps_pe) / (2 * n_pp * k_X^2));
    Q_up = min(Q_X + beta, 1);                  % a Z kulcs fázishibájának felső korlátja
    % A Cascade blokkméretéhez az X-teszt QBER-jének Laplace-becslése: (hibák + 1)/(k + 2).
    % Sok tesztbitnél ez gyakorlatilag Q_X, de sosem 0: ha kevés X-bit mellett véletlenül egy
    % hiba sincs, Q_X = 0-val a blokk az egész frame lenne, és a Cascade alig javítana.
    % (A bit-flip zaj miatt a Z-kulcs QBER-je a Q_X-nél nagyobb is lehet.)
    Q_ec = (Q_X*k_X + 1) / (k_X + 2);

    fprintf('1. Paraméterbecslés (efficient BB84): %d siftelt bit (Z: %d, X: %d)\n', n_sift, n_Z, n_X);
    fprintf('   X-bázis (teszt): %d bit, QBER = %.4f%% | a Z kulcs fázishibája <= %.4f%% (Serfling, beta = %.4f%%)\n', ...
        k_X, 100*Q_X, 100*Q_up, 100*beta);
    fprintf('   Z-bázis (kulcs): %d bit, mind a kulcsra megy | a Cascade blokkmérete az X-teszt QBER-jéből\n', n_pp);
    if Q_X > Q_tol
        fprintf('   Az X-teszt QBER-je a %.2f%%-os küszöb fölött van: a protokoll leáll, nincs kulcs.\n', 100*Q_tol);
        return;
    end
else
    % ----- 1. Paraméterbecslés (normál BB84: vegyes minta) -----
    % A siftelt bitek véletlen részét (Z és X vegyesen) nyilvánosan összevetik, majd
    % eldobják; a kulcs a maradék, mindkét bázisból.
    k_pe  = round(v_pe * n_sift); %#ok<UNRCH> a mintába kerülő bitek száma (efficient = 1-nél nem fut le)
    is_pe = false(1, n_sift); % a mintába kerülő bitek indexe
    is_pe(randperm(n_sift, k_pe)) = true; % a mintába kerülő bitek indexének a véletlen kiválasztása
    Q_k   = nnz(key_a(is_pe) ~= key_b(is_pe)) / max(k_pe, 1); % a mintában mért QBER
    ka    = key_a(~is_pe);  % a maradék siftelt bitek (Alice)
    kb    = key_b(~is_pe);  % a maradék siftelt bitek (Bob)
    kev   = key_ev(~is_pe); % ezeket a kulcsbiteket Eve biztosan ismeri
    n_pp  = numel(ka);      % utófeldolgozásra maradó bitek száma
    if k_pe == 0 || n_pp == 0 % túl kevés a siftelt bit, nincs kulcs
        fprintf('Túl kevés a siftelt bit (%d), nincs kulcs.\n', n_sift);
        return;
    end

    % Serfling-egyenlőtlenség: a maradék n bit a teljes N = n + k bit véletlen részhalmaza,
    % ezért P(Q_n >= Q_k + beta) <= exp(-2 n k^2 beta^2 / (N (k+1))). Ebből beta:
    beta = sqrt(n_sift * (k_pe + 1) * log(1/eps_pe) / (2 * n_pp * k_pe^2)); % a maradék QBER-jének felső korlátja a mintából becsülve
    Q_up = min(Q_k + beta, 1); % kulcsbitek QBER-jének felső korlátja a mintából becsülve
    Q_ec = (Q_k*k_pe + 1) / (k_pe + 2);   % a Cascade blokkméretéhez: Laplace-becslés, sosem 0

    fprintf('1. Paraméterbecslés (normál BB84): %d siftelt bitből %d mintabit, %d marad\n', n_sift, k_pe, n_pp);
    fprintf('   Minta QBER: %.4f%% | felső korlát a maradékra (Serfling): %.4f%%\n', 100*Q_k, 100*Q_up);
    if Q_k > Q_tol
        fprintf('   A minta QBER a %.2f%%-os küszöb fölött van: a protokoll leáll, nincs kulcs.\n', 100*Q_tol);
        return;
    end
end

% ----- 2-3. Hibajavítás (Cascade) és megerősítés, frame-enként -----
n_frames   = ceil(n_pp / n_frame);  % a frame-ek száma a hibajavításnál
% Egyforma hosszú (legfeljebb n_frame bites) frame-ek: egy néhány bites utolsó frame-ben a
% Cascade blokkja már az egész frame lenne, így a páros számú hibát nem találná meg.
hatar      = round(linspace(0, n_pp, n_frames + 1));   % a frame-ek határai
kept       = false(1, n_pp);        % a megerősítésen átment bitek
leak_kept  = 0;                     % a megtartott frame-ek nyilvános paritásbitjei
n_kept     = 0;                     % a megtartott frame-ek száma
n_err_pre  = nnz(ka ~= kb);         % a hibák száma a Cascade előtt
for f = 1:n_frames
    idx = hatar(f) + 1 : hatar(f+1);  % az f-edik frame indexei
    fa  = ka(idx);                  % a frame Alice-nál
    fb  = kb(idx);                  % a frame Bobnál, ezt javítjuk
    n_f = numel(idx);               % a frame hossza
    if n_f == 0
        % TODO: a frame lehet 0 hosszú?
        continue;
    end

    % --- Cascade: Bob kijavítja fb-t Alice fa-jára ---
    % Egy kör: véletlen keverés, blokkokra osztás, a páratlan blokkokban bináris
    % kereséssel a hiba megkeresése. Cascade-hatás: a kijavított bit a korábbi körök
    % blokkjainak paritását is megfordítja, így ott újabb hibák kereshetők meg.
    % leak = a nyilvánosan elküldött paritásbitek száma. Az fa-t a kód csak a
    % paritásokhoz olvassa, ezek mindegyike beleszámít a leak-be.
    perm  = cell(1, n_pass);        % perm{p}: a p-edik kör keverése
    pos   = cell(1, n_pass);        % pos{p}(i): az i-edik bit helye a keverés után
    odd   = cell(1, n_pass);        % odd{p}(j): a j-edik blokk paritása eltér-e
    k_blk = zeros(1, n_pass);       % blokkméret körönként: 0.73/Q_ec, utána duplázódik
    leak  = 0;

    % egy kör: a blokkméret a mintában mért QBER alapján, majd minden körben duplázódik
    for p = 1:n_pass
        k_blk(p) = min(n_f, ceil(0.73/Q_ec * 2^(p-1))); % a blokkméret nem lehet nagyobb a frame-nél
        perm{p}  = randperm(n_f);       % véletlen sorrend
        pos{p}(perm{p}) = 1:n_f;        % a keverés utáni pozíciók

        n_blk  = ceil(n_f / k_blk(p));  % a blokkok száma, az utolsó blokk rövidebb lehet
        diff_p = [fa(perm{p}) ~= fb(perm{p}), false(1, n_blk*k_blk(p) - n_f)];  % 1, ahol Alice és Bob bitje eltér,  false-al feltöltjük a paritás számoláshoz
        odd{p} = mod(sum(reshape(diff_p, k_blk(p), n_blk), 1), 2) == 1;         % a blokkok paritása (true = páratlan)
        leak   = leak + n_blk;      % minden blokk paritása nyilvános, ezért a leak-be számít

        todo = [repmat(p, 1, nnz(odd{p})); find(odd{p})];    % javítandó (kör, blokk) párok
        % amiíg van javítandó blokk, addig keresünk hibát bináris kereséssel
        while ~isempty(todo)
            % utolsó javítandó blokk: a kör és a blokkindex
            % mindig a legutolsó blokkot javítjuk, mert az új hibák a korábbi blokkokban is lehetnek
            pq  = todo(1,end);
            blk = todo(2,end);
            todo(:,end) = [];
            if ~odd{pq}(blk)
                continue;           % közben páros lett, a következő blokkot javítjuk
            end

            % bináris keresés: a bal fél paritásából a jobb felé is következik
            ib = perm{pq}((blk-1)*k_blk(pq) + 1 : min(blk*k_blk(pq), n_f)); % a javítandó blokk indexei a keverés előtti frame-ben

            % a blokkban páratlan sok hiba van
            while numel(ib) > 1
                fel  = floor(numel(ib) / 2);
                % Alice elküldi a bal fél paritását, Bob kiszámolja a sajátját, és összevetik
                leak = leak + 1;
                % Ha a bal fél páratlan, akkor a hiba ott van, különben a jobb félben. A bal fél indexei: ib(1:fel)
                if mod(nnz(fa(ib(1:fel)) ~= fb(ib(1:fel))), 2) == 1
                    ib = ib(1:fel);
                else
                    ib = ib(fel+1:end);
                end
            end
            % a blokkban egyetlen hiba maradt, azt kijavítjuk
            fb(ib) = ~fb(ib);

            % a javított bit minden eddigi kör blokkjának paritását megfordítja
            for r = 1:p
                % a javított bit a r-edik kör keverése után melyik blokkba esik
                jb = ceil(pos{r}(ib) / k_blk(r));
                % a blokk paritása megfordul, ha eddig páratlan volt, most páros lesz, és fordítva
                odd{r}(jb) = ~odd{r}(jb);
                if odd{r}(jb)
                    % a blokk most páratlan, ezért újra kell keresni a hibát bináris kereséssel
                    todo(:,end+1) = [r; jb]; %#ok<SAGROW>
                end
            end
        end
    end
    % kijavított frame Bobnál
    kb(idx) = fb;

    % --- Megerősítés: mindketten kiszámolják ugyanannak a véletlen hash-nek a képét ---
    % Kétuniverzális Toeplitz-hash: y = T x (mod 2)
    % T egy t_conf x n_f-es véletlen Toeplitz-mátrix, T(i,j) = seed(i - j + n_f)
    
    % A hash hossza t_conf bit, a frame hossza n_f bit
    % A seed hossza n_f + t_conf - 1 bit, a Toeplitz-mátrix minden átlója azonos
    % A toeplitz(c, r) az első oszlopból (c) és az első sorból (r) építi fel a mátrixot:
    %   c = seed(n_f : n_f+t_conf-1)   első oszlop, j = 1:  T(i,1) = seed(i - 1 + n_f)
    %   r = seed(n_f : -1 : 1)         első sor,    i = 1:  T(1,j) = seed(1 - j + n_f)

    % véletlen bitet sorsolunk a seed-hez, a seed hossza n_f + t_conf - 1, Alice és Bob ugyanazt használja, a seed nyilvános
    % Minden frame-hez újat sorsol, a Cascade után
    seed = rand(1, n_f + t_conf - 1) < 0.5;
    % A Toeplitz-mátrixot a seed-ből építjük fel, majd a frame-eket hash-eljük
    T    = toeplitz(double(seed(n_f : n_f+t_conf-1)), double(seed(n_f : -1 : 1)));
    % A hash-elt kulcsok: Alice és Bob frame-jeit hash-eljük, majd összevetjük
    hash = mod(T * double([fa(:), fb(:)]), 2) == 1;   % 1. oszlop: Alice hash-e, 2. oszlop: Bobé
    if isequal(hash(:,1), hash(:,2))
        kept(idx) = true;                   % a frame bitjei maradnak
        leak_kept = leak_kept + leak;       % a nyilvános paritásbitek száma a megtartott frame-ekből
        n_kept    = n_kept + 1;             % a megtartott frame-ek száma
    end
end
% Alice kulcsa, Bob kulcsa, a megerősítésen átment bitek, a nyilvános paritásbitek száma
ka = ka(kept);
kb = kb(kept);
n_rec = numel(ka);
n_eve_rec = nnz(kev(kept));         % az egyeztetett kulcs Eve által biztosan ismert bitjei

fprintf('2. Cascade: %d frame, %d kör, első blokkméret %d bit | %d hiba volt a maradékban\n', ...
    n_frames, n_pass, min(n_frame, ceil(0.73/Q_ec)), n_err_pre);
fprintf('3. Megerősítés (%d bites hash): %d/%d frame maradt, %d bit | észrevétlen hiba: %d\n', ...
    t_conf, n_kept, n_frames, n_rec, nnz(ka ~= kb));
if n_rec == 0
    fprintf('   Egy frame sem ment át a megerősítésen, nincs kulcs.\n');
    return;
end

% ----- Egyeztetett kulcs (titkosságerősítés nélkül) -----
% A hibajavítás és a megerősítés utáni közös kulcs. Ez még NEM titkos: Eve ismerheti
% egy részét (kvantumcsatorna) és látta a nyilvános paritás- és hash-biteket.
T_real = N_total / f_rep;

fprintf('\n--- Egyeztetett kulcs (titkosságerősítés nélkül) ---\n');
fprintf('Siftelt %d -> becslés után %d -> megerősítés után %d bit\n', n_sift, n_pp, n_rec);
fprintf('Egyeztetett kulcsráta: %.4g bit/s | nyilvános bitek: %d paritás + %d hash (%.2f%%)\n', ...
    n_rec/T_real, leak_kept, t_conf*n_kept, 100*(leak_kept + t_conf*n_kept)/n_rec);
fprintf('Alice és Bob kulcsa azonos: %d | Bias: P(0) = %.6f\n', isequal(ka, kb), mean(~ka));
if tamadas == 1
    % Eve a jó bázisban mért biteket biztosan ismeri (a többit csak 50%-ban találná el),
    % és hallotta a nyilvános paritás- és hash-biteket is
    fprintf('\n--- Eve (intercept-resend) ---\n');
    fprintf('Eve biztosan ismeri az egyeztetett kulcs %d bitjét (%.3f%%)\n', n_eve_rec, 100*n_eve_rec/n_rec);
    fprintf('  ezen felül hallotta a %d nyilvános (paritás + hash) bitet\n', leak_kept + t_conf*n_kept);
end
fprintf('Utófeldolgozás futásideje: %.1f s\n', toc);


%% Helyi függvény
function [P0, P1] = foton_tabla(rho, Pi, transmittance, p_dep, p_bf, eta_D)
% Egy foton klikk-valószínűségei (4 állapot x 2 bázis) adott zaj- és detektor-paraméterekkel,
% ugyanúgy, mint a szkript elején: Kraus-csatorna (depolarizáció -> bit-flip -> csillapítás),
% majd a POVM (E_k = eta_k * Pi_k). A romló paraméterekhez menet közben újra kell számolni.
I2 = eye(2);
X  = [0 1; 1 0];
Y  = [0 -1i; 1i 0];
Z  = [1 0; 0 -1];
K_dep  = {sqrt(1 - p_dep) * I2, sqrt(p_dep/3) * X, sqrt(p_dep/3) * Y, sqrt(p_dep/3) * Z};
K_bf   = {sqrt(1 - p_bf) * I2, sqrt(p_bf) * X};
K_loss = sqrt(transmittance) * I2;
P0 = zeros(4, 2);
P1 = zeros(4, 2);
for j = 1:4
    rho_B = zeros(2);
    for a2 = 1:numel(K_bf)
        for a3 = 1:numel(K_dep)
            K = K_loss * K_bf{a2} * K_dep{a3};
            rho_B = rho_B + K * rho(:,:,j) * K';
        end
    end
    for b = 1:2
        P0(j,b) = real(trace(eta_D(1) * Pi(:,:,1,b) * rho_B));
        P1(j,b) = real(trace(eta_D(2) * Pi(:,:,2,b) * rho_B));
    end
end
end