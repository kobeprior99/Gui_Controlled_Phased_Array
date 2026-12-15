%% HG10 Mode Purity (Normalized Inner Product) -- 4x4 Isotropic Antenna Array
% Nx x Ny isotropic elements in the xy-plane. Binary 0/180 deg element
% phases approximate HG10 (left half = 0 deg, right half = 180 deg).
% The field is evaluated on the transverse plane z = z_ff = 2*D^2/lambda.
%
% Purity is the normalized inner product (projection) of the simulated
% field onto the ideal HG10 field on that plane:
%
%   P_10 = |<E_10, E_sim>|^2 / ( <E_10, E_10> * <E_sim, E_sim> )
%   <A,B> = integral integral conj(A(x,y)) * B(x,y) dx dy
%
% Ideal HG10 (Gaussian beam, mode (m,n) = (1,0)):
%   E_10 = E0 * (w0/w(z)) * H1(sqrt2*x/w) * H0(sqrt2*y/w)
%          * exp(-(x^2+y^2)/w^2) * exp(j*Phi(x,y,z))
%   w(z)   = w0*sqrt(1+(z/zR)^2),  zR = pi*w0^2/lambda
%   R(z)   = z*(1+(zR/z)^2)
%   Phi    = -k*z - k*(x^2+y^2)/(2R(z)) + (m+n+1)*atan(z/zR)
%            (exp(-jkr) convention, matching the spherical waves below)
% The beam waist w0 is tied to the array aperture width.
%
% Four cases are compared with the SAME random draws (same style as the
% OAM simulator: 3-sigma convention, hard-clipped):
%   Ideal | Phase error only | Amplitude error only | Both
% Then a Monte Carlo over many draws gives the purity distribution.
%
% Because P is normalized, E0, global phase, and overall amplitude drop out.

clear; clc; close all;

%% ---------------- Global Plot Style Defaults ----------------
set(groot, 'defaultAxesFontSize', 14);
set(groot, 'defaultAxesLabelFontSizeMultiplier', 1.15);
set(groot, 'defaultAxesTitleFontSizeMultiplier', 1.25);
set(groot, 'defaultAxesFontName', 'Helvetica');

set(groot, 'defaultLegendFontSize', 12);
set(groot, 'defaultLegendFontName', 'Helvetica');

set(groot, 'defaultLineMarkerSize', 8);
set(groot, 'defaultLineLineWidth', 1.5);

set(groot, 'defaultTextFontSize', 14);
set(groot, 'defaultColorbarFontSize', 12);

%% ---------------- User Parameters ----------------
dx_m   = 48.3e-3;   % element spacing in x [m]
dy_m   = 56.4e-3;   % element spacing in y [m]
Nx     = 4;         % elements in x
Ny     = 4;         % elements in y
f0     = 2.1e9;     % operating frequency [Hz]

m_mode = 1;         % ideal HG order in x
n_mode = 0;         % ideal HG order in y   (HG10)

% ---- Beam waist tied to aperture ----
% Aperture width along x (the direction HG10 varies in). Alternatives:
%   (Nx-1)*dx_m   center-to-center width
%   Nx*dx_m/2     treat the aperture width as the beam DIAMETER (w0 = radius)
%   Ny*dy_m       y-width
w0_scale = 0.5;                 % sweep this to see how purity depends on w0
w0       = w0_scale * Nx*dx_m;  % beam waist radius [m]

% ---- Observation plane ----
theta_max_deg = 40;             % half-angle of plane (sets the integration window)
Npts          = 301;

% ---- Digital phase shifter error model (same as OAM sim) ----
phase_error_rms = 10.5;   % [deg], treated as 3-sigma bound, hard-clipped

% ---- Amplitude (gain) error model across ports (same as OAM sim) ----
amplitude_error_rms = 1;  % [dB], same 3-sigma convention, hard-clipped
                          % (OAM sim used 10 dB; 10 dB is huge -- adjust as needed)

N_mc = 5000;              % Monte Carlo trials
rng(0);                   % seed for repeatability

%% ---------------- Constants ----------------
c0      = 299792458;
lambda0 = c0/f0;
k0      = 2*pi/lambda0;

%% ---------------- Array Geometry (centered on origin) ----------------
ix = (0:Nx-1) - (Nx-1)/2;
iy = (0:Ny-1) - (Ny-1)/2;

[Xe, Ye] = meshgrid(ix*dx_m, iy*dy_m);
Xe = Xe(:); Ye = Ye(:); Ze = zeros(size(Xe));
Nelem = numel(Xe);

%% ---------------- Far-field Distance ----------------
Dmat = sqrt((Xe - Xe').^2 + (Ye - Ye').^2);
D    = max(Dmat(:));
z_ff = 2*D^2/lambda0;

zR   = pi*w0^2/lambda0;
wz   = w0*sqrt(1 + (z_ff/zR)^2);
Rz   = z_ff*(1 + (zR/z_ff)^2);

fprintf('Wavelength lambda0       = %.4f m\n', lambda0);
fprintf('Max element separation D = %.4f m\n', D);
fprintf('Far-field distance z_ff  = %.4f m\n', z_ff);
fprintf('Beam waist w0           = %.4f m  (scale %.2f x aperture width %.4f m)\n', w0, w0_scale, Nx*dx_m);
fprintf('Rayleigh range zR        = %.4f m\n', zR);
fprintf('w(z_ff)                  = %.4f m\n', wz);
fprintf('R(z_ff)                  = %.4f m\n\n', Rz);

%% ---------------- Observation Plane at z = z_ff ----------------
span = z_ff*tan(deg2rad(theta_max_deg));
xv = linspace(-span, span, Npts);
yv = linspace(-span, span, Npts);
[Xo, Yo] = meshgrid(xv, yv);
Zo = z_ff*ones(size(Xo));

% Trapezoidal integration weights (Ny x Nx, same layout as Xo)
wxv = trap_weights(xv);  wyv = trap_weights(yv);
W   = wyv(:)*wxv;

%% ---------------- Element Green's Functions (exact spherical waves) ----------------
% Column n of G = field of element n on the plane for unit excitation.
G = zeros(numel(Xo), Nelem);
for n = 1:Nelem
    Rn = sqrt((Xo-Xe(n)).^2 + (Yo-Ye(n)).^2 + (Zo-Ze(n)).^2);
    G(:,n) = reshape(exp(-1j*k0*Rn) ./ Rn, [], 1);
end

%% ---------------- Ideal HG10 Reference Field ----------------
Eref = hg_ideal(Xo, Yo, z_ff, w0, lambda0, m_mode, n_mode);

%% ---------------- Inner-Product Machinery ----------------
% <Eref,Esim> = bvec * exc,   <Esim,Esim> = exc' * Gram * exc
% (exact, and lets the Monte Carlo run without re-evaluating the field)
bvec      = (conj(Eref(:)).*W(:)).' * G;        % 1 x Nelem
Gram      = G' * (W(:).*G);                     % Nelem x Nelem
Eref_norm = sum(abs(Eref(:)).^2 .* W(:));       % <Eref,Eref>

purity = @(exc) abs(bvec*exc)^2 / (Eref_norm * real(exc'*Gram*exc));

%% ---------------- HG10 Element Phase Assignment ----------------
% Left half (x<0) = 0 deg, right half (x>0) = 180 deg
elem_phase0 = zeros(Nelem,1);
elem_phase0(Xe > 0) = pi;

%% ---------------- Error Draw (single realization for the 4-case comparison) ----------------
[phi_err, amp_lin] = draw_errors(Nelem, phase_error_rms, amplitude_error_rms);
amp_dB = 20*log10(amp_lin);

fprintf('Phase-shifter error: spec RMS = %.2f deg, realized RMS = %.3f deg\n', ...
    phase_error_rms, rad2deg(sqrt(mean(phi_err.^2))));
fprintf('Amplitude error:     spec RMS = %.2f dB,  realized RMS = %.3f dB\n\n', ...
    amplitude_error_rms, sqrt(mean(amp_dB.^2)));

cases = {'Ideal', 'Phase error', 'Amplitude error', 'Phase + amplitude'};
Ncase = numel(cases);
EXC = zeros(Nelem, Ncase);
EXC(:,1) = exp(1j*elem_phase0);
EXC(:,2) = exp(1j*(elem_phase0 + phi_err));
EXC(:,3) = amp_lin .* exp(1j*elem_phase0);
EXC(:,4) = amp_lin .* exp(1j*(elem_phase0 + phi_err));

P_case = zeros(1, Ncase);
for c = 1:Ncase
    P_case(c) = purity(EXC(:,c));
end

fprintf('HG%d%d purity (normalized inner product with ideal Gaussian-beam HG%d%d)\n', ...
    m_mode, n_mode, m_mode, n_mode);
for c = 1:Ncase
    fprintf('  %-20s P = %6.2f %%\n', cases{c}, 100*P_case(c));
end
fprintf('\n');

%% ---------------- Field Plots: Reference vs. Each Case ----------------
Eref_dB = 20*log10(abs(Eref)/max(abs(Eref(:))));

figure('Name','HG10 Fields vs Ideal Reference', 'Position',[50 50 2000 720]);
tl = tiledlayout(2, Ncase+1, 'Padding','compact', 'TileSpacing','compact');

% Reference column
nexttile(1);
imagesc(xv, yv, Eref_dB); axis xy equal tight; clim([-30 0]);
title('Ideal HG_{10} |E|'); ylabel('y [m]'); xlabel('x [m]');
nexttile(Ncase+2);
imagesc(xv, yv, rad2deg(angle(Eref))); axis xy equal tight;
colormap(gca,'hsv'); clim([-180 180]);
title('Ideal HG_{10} phase'); ylabel('y [m]'); xlabel('x [m]');

for c = 1:Ncase
    Esim = reshape(G*EXC(:,c), size(Xo));
    ip   = sum(sum(conj(Eref).*Esim.*W));
    Esim_al = Esim * exp(-1j*angle(ip));          % remove global phase offset vs. reference
    Esim_dB = 20*log10(abs(Esim)/max(abs(Esim(:))));

    nexttile(c+1);
    imagesc(xv, yv, Esim_dB); axis xy equal tight; clim([-30 0]);
    xlabel('x [m]');
    title({cases{c}, sprintf('P = %.1f%%', 100*P_case(c))});
    if c == Ncase, cb = colorbar; cb.Label.String = '|E| [dB, norm.]'; end

    nexttile(Ncase+2+c);
    imagesc(xv, yv, rad2deg(angle(Esim_al))); axis xy equal tight;
    colormap(gca,'hsv'); clim([-180 180]);
    xlabel('x [m]');
    title('Phase (aligned to ref.)');
    if c == Ncase, cb = colorbar; cb.Label.String = 'Phase [deg]'; end
end
sgtitle(sprintf('Array field at z_{ff} = %.3f m vs. ideal HG_{%d%d} (w_0 = %.3f m)', ...
    z_ff, m_mode, n_mode, w0));

%% ---------------- Figure: Ideal (top) vs. Array, No Errors (bottom) ----------------
E_arr    = reshape(G*EXC(:,1), size(Xo));              % case 1 = no phase/amplitude error
ip_arr   = sum(sum(conj(Eref).*E_arr.*W));
E_arr_al = E_arr * exp(-1j*angle(ip_arr));             % remove global phase offset vs. ideal
E_arr_dB = 20*log10(abs(E_arr)/max(abs(E_arr(:))));

figure('Name','Ideal HG10 vs Array (No Errors)', 'Position',[100 100 1100 900]);
tiledlayout(2,2,'Padding','compact','TileSpacing','compact');

% Top row: ideal
nexttile;
imagesc(xv, yv, Eref_dB); axis xy equal tight; clim([-30 0]);
c = colorbar; c.Label.String = '|E| [dB, normalized]';
ylabel('y [m]'); title('Ideal HG_{10} Magnitude');

nexttile;
imagesc(xv, yv, rad2deg(angle(Eref))); axis xy equal tight;
colormap(gca,'hsv'); clim([-180 180]);
c = colorbar; c.Label.String = 'Phase [deg]';
title('Ideal HG_{10} Phase');

% Bottom row: array, no errors
nexttile;
imagesc(xv, yv, E_arr_dB); axis xy equal tight; clim([-30 0]);
c = colorbar; c.Label.String = '|E| [dB, normalized]';
xlabel('x [m]'); ylabel('y [m]'); title('Array Magnitude (no errors)');

nexttile;
imagesc(xv, yv, rad2deg(angle(E_arr_al))); axis xy equal tight;
colormap(gca,'hsv'); clim([-180 180]);
c = colorbar; c.Label.String = 'Phase [deg]';
xlabel('x [m]'); title('Array Phase (no errors, aligned to ideal)');

sgtitle(sprintf('z_{ff} = %.3f m, w_0 = %.3f m, purity = %.1f%%', z_ff, w0, 100*P_case(1)));

%% ---------------- Element Excitation (with errors) ----------------
figure('Name','Element Excitation (Phase + Amplitude Error)', 'Position',[100 100 1100 450]);
tiledlayout(1,2,'Padding','compact','TileSpacing','compact');
nexttile;
scatter(Xe*1e3, Ye*1e3, 160, mod(rad2deg(elem_phase0 + phi_err), 360), 'filled');
axis equal; grid on; colormap(gca,'hsv'); clim([0 360]);
c = colorbar; c.Label.String = 'Phase [deg]';
xlabel('x [mm]'); ylabel('y [mm]');
title(sprintf('Element Phase (RMS err = %.1f deg)', phase_error_rms));
nexttile;
scatter(Xe*1e3, Ye*1e3, 160, amp_dB, 'filled');
axis equal; grid on; colormap(gca,'parula');
c = colorbar; c.Label.String = 'Amplitude [dB]';
xlabel('x [mm]'); ylabel('y [mm]');
title(sprintf('Element Amplitude (RMS err = %.1f dB)', amplitude_error_rms));

%% ---------------- Bar Chart: Purity by Case ----------------
figure('Name','HG10 Purity by Case', 'Position',[150 150 800 550]);
bar(1:Ncase, 100*P_case, 0.6, 'FaceColor', [0.2 0.4 0.8]);
hold on;
for c = 1:Ncase
    text(c, 100*P_case(c) + 2, sprintf('%.1f%%', 100*P_case(c)), ...
        'HorizontalAlignment','center', 'FontSize', 12);
end
hold off; grid on;
set(gca, 'XTick', 1:Ncase, 'XTickLabel', cases);
ylabel('HG_{10} purity [%]'); ylim([0 100]);
title('HG_{10} Purity: <E_{10},E_{sim}> normalized inner product');

%% ---------------- Monte Carlo over Error Draws ----------------
P_mc = zeros(N_mc, 3);    % phase only | amplitude only | both
for t = 1:N_mc
    [pe, al] = draw_errors(Nelem, phase_error_rms, amplitude_error_rms);
    P_mc(t,1) = purity(exp(1j*(elem_phase0 + pe)));
    P_mc(t,2) = purity(al .* exp(1j*elem_phase0));
    P_mc(t,3) = purity(al .* exp(1j*(elem_phase0 + pe)));
end

mc_names = cases(2:4);
fprintf('Monte Carlo (%d trials), purity [%%]:\n', N_mc);
fprintf('  %-20s %8s %8s %8s %8s\n', '', 'mean', 'median', '5th pct', 'min');
for k = 1:3
    s = sort(P_mc(:,k));
    fprintf('  %-20s %8.2f %8.2f %8.2f %8.2f\n', mc_names{k}, ...
        100*mean(s), 100*median(s), 100*s(max(1,round(0.05*N_mc))), 100*s(1));
end
fprintf('  %-20s %8.2f   (ideal, no error)\n', 'Ideal', 100*P_case(1));

figure('Name','HG10 Purity Monte Carlo', 'Position',[200 200 900 550]);
hold on;
cols = lines(3);
for k = 1:3
    histogram(100*P_mc(:,k), 40, 'Normalization','probability', ...
        'FaceColor', cols(k,:), 'FaceAlpha', 0.5, 'DisplayName', mc_names{k});
end
xline(100*P_case(1), 'k--', 'LineWidth', 2, 'DisplayName', 'Ideal (no error)');
hold off; grid on;
xlabel('HG_{10} purity [%]'); ylabel('Probability');
title(sprintf('Purity distribution, %d draws (\\sigma_\\phi = %.1f deg/3, \\sigma_A = %.1f dB/3)', ...
    N_mc, phase_error_rms, amplitude_error_rms));
legend('Location','northwest');

%% ==================== Local Functions ====================
function E = hg_ideal(X, Y, z, w0, lambda, m, n)
    % Ideal HG_mn Gaussian-beam field on the plane z (exp(-jkr) convention).
    k  = 2*pi/lambda;
    zR = pi*w0^2/lambda;
    wz = w0*sqrt(1 + (z/zR)^2);
    Rz = z*(1 + (zR/z)^2);
    gouy = atan(z/zR);
    rho2 = X.^2 + Y.^2;
    Hm = hermite_poly(sqrt(2)*X/wz, m);
    Hn = hermite_poly(sqrt(2)*Y/wz, n);
    E  = (w0/wz) * Hm .* Hn .* exp(-rho2/wz^2) ...
         .* exp(1j*(-k*z - k*rho2/(2*Rz) + (m+n+1)*gouy));
end

function H = hermite_poly(u, n)
    % Physicists' Hermite polynomial H_n(u) via recurrence
    % H_{k+1} = 2u H_k - 2k H_{k-1}  (no symbolic toolbox needed).
    Hkm1 = ones(size(u));
    if n == 0, H = Hkm1; return; end
    Hk = 2*u;
    for k = 1:n-1
        Hkp1 = 2*u.*Hk - 2*k*Hkm1;
        Hkm1 = Hk;
        Hk   = Hkp1;
    end
    H = Hk;
end

function wts = trap_weights(v)
    % Trapezoidal integration weights for grid v.
    d   = diff(v(:)).';
    wts = zeros(1, numel(v));
    wts(1:end-1) = wts(1:end-1) + d/2;
    wts(2:end)   = wts(2:end)   + d/2;
end

function [phi_err, amp_lin] = draw_errors(Nelem, ph_rms_deg, amp_rms_dB)
    % Same model as the OAM simulator: sigma = spec/3, hard-clipped to +/- spec.
    p = (ph_rms_deg/3) * randn(Nelem, 1);
    p = max(min(p, ph_rms_deg), -ph_rms_deg);
    a = (amp_rms_dB/3) * randn(Nelem, 1);
    a = max(min(a, amp_rms_dB), -amp_rms_dB);
    phi_err = deg2rad(p);
    amp_lin = 10.^(a/20);
end