%% OAM Antenna Array Radiation Pattern Simulator
% Nx x Ny isotropic element array in the xy-plane. Element excitation phase
% is set to l_mode * (azimuthal angle of the element about the array
% center), which generates an orbital-angular-momentum (OAM) mode l_mode.
% The field is evaluated on a transverse plane at the far-field distance
% z_ff = 2*D^2/lambda, where D is the largest element-to-element
% separation in the array.
%
% The ring contour used for the OAM phase-ramp check and the mode purity
% integral is overlaid on the magnitude and phase plots. Its radius is
% chosen from the computed field: either the crest of the donut ('peak')
% or the first radius where |E| rises out of the on-axis null
% ('threshold').

clear; clc; close all;

%% ---------------- Global Plot Style Defaults ----------------
set(groot, 'defaultAxesFontSize', 14);                    % axes tick label font size
set(groot, 'defaultAxesLabelFontSizeMultiplier', 1.15);   % xlabel/ylabel relative to axes font
set(groot, 'defaultAxesTitleFontSizeMultiplier', 1.25);   % title relative to axes font
set(groot, 'defaultAxesFontName', 'Helvetica');

set(groot, 'defaultLegendFontSize', 12);
set(groot, 'defaultLegendFontName', 'Helvetica');

set(groot, 'defaultLineMarkerSize', 8);                   % marker size for line objects
set(groot, 'defaultLineLineWidth', 1.5);

set(groot, 'defaultTextFontSize', 14);                    % catches text(), colorbar labels, etc.
set(groot, 'defaultColorbarFontSize', 12);

ellTeX = '$\ell$';   % LaTeX script-l symbol (used with 'Interpreter','latex')

%% ---------------- User Parameters ----------------
dx_m   = 57.5e-3;   % element spacing in x [m]
dy_m   = 50e-3;     % element spacing in y [m]
%dx_m  = 57.5e-3;   % element spacing in x [m]
%dy_m  = 57.5e-3;   % element spacing in y [m]
Nx     = 4;         % elements in x
Ny     = 4;         % elements in y
f0     = 2e9;       % operating frequency [Hz]
l_mode = 3;         % OAM mode number ell (integer, +/-). Change to sweep modes.

% ---- Integration ring selection ----
ring_method = 'threshold';      % 'peak'      -> crest of the donut (first local max after the null)
                           % 'threshold' -> first radius where |E| rises out of the null
ring_thresh_dB = 0;       % threshold level for 'threshold' method [dB re. profile peak]
ring_min_prominence = 0.05;% min prominence for peak detection (normalized profile)

% ---- Digital phase shifter error model ----
phase_error     = false;   % toggle random per-element phase-shifter error on/off
phase_error_rms = 10.5;    % reported RMS phase error of the digital phase shifters [deg]
                           % (treated as a 3-sigma bound so ~99.7% of draws fall in
                           %  [-phase_error_rms, +phase_error_rms]; hard-clipped below)

% ---- Amplitude (gain) error model across ports ----
amplitude_error     = false;   % toggle random per-element amplitude error on/off
amplitude_error_rms = 10;      % reported RMS amplitude error across ports [dB]
                               % (same 3-sigma convention as phase_error, hard-clipped below)

rng(0);   % seed for repeatability; comment out for a fresh draw each run

%% ---------------- Constants ----------------
c0      = 299792458;     % speed of light [m/s]
lambda0 = c0/f0;         % free-space wavelength [m]
k0      = 2*pi/lambda0;  % free-space wavenumber [rad/m]

%% ---------------- Array Geometry (centered on origin) ----------------
ix = (0:Nx-1) - (Nx-1)/2;   % centered index, e.g. [-1.5 -0.5 0.5 1.5]
iy = (0:Ny-1) - (Ny-1)/2;

[Xe, Ye] = meshgrid(ix*dx_m, iy*dy_m);
Xe = Xe(:); Ye = Ye(:); Ze = zeros(size(Xe));   % elements lie in z = 0 plane
Nelem = numel(Xe);

%% ---------------- OAM Phase Assignment ----------------
% Azimuthal angle of each element measured from the +x axis.
phi_elem = atan2(Ye, Xe);          % [rad], range (-pi, pi]

elem_phase = l_mode * phi_elem;    % excitation phase for this OAM mode

% ---- Apply digital phase-shifter RMS error, if enabled ----
if phase_error
    phase_error_std_deg = phase_error_rms / 3;                  % 3*sigma = spec'd bound
    phase_err_deg = phase_error_std_deg * randn(Nelem, 1);      % N(0, sigma^2) per element
    phase_err_deg = max(min(phase_err_deg, phase_error_rms), -phase_error_rms);  % hard clip to +/- spec
    elem_phase = elem_phase + deg2rad(phase_err_deg);

    fprintf('Phase-shifter error ENABLED: sigma = %.3f deg, spec RMS = %.2f deg\n', ...
        phase_error_std_deg, phase_error_rms);
    fprintf('  Realized RMS error this run = %.3f deg\n', sqrt(mean(phase_err_deg.^2)));
end

elem_amp = ones(Nelem, 1);         % isotropic elements, uniform amplitude

% ---- Apply per-port amplitude error, if enabled ----
if amplitude_error
    amplitude_error_std_dB = amplitude_error_rms / 3;           % same 3-sigma convention as phase error
    amp_err_dB = amplitude_error_std_dB * randn(Nelem, 1);      % N(0, sigma^2) per element, in dB
    amp_err_dB = max(min(amp_err_dB, amplitude_error_rms), -amplitude_error_rms);  % hard clip to +/- spec
    elem_amp = elem_amp .* 10.^(amp_err_dB/20);                 % dB -> linear field scale factor

    fprintf('Amplitude error ENABLED: sigma = %.3f dB, spec RMS = %.2f dB\n', ...
        amplitude_error_std_dB, amplitude_error_rms);
    fprintf('  Realized RMS error this run = %.3f dB\n', sqrt(mean(amp_err_dB.^2)));
end

excitation = elem_amp .* exp(1j*elem_phase);

%% ---------------- Far-field Distance ----------------
% D = largest separation between any two elements in the array
Dmat = sqrt((Xe - Xe').^2 + (Ye - Ye').^2);
D    = max(Dmat(:));
z_ff = 2*D^2/lambda0;

fprintf('Wavelength lambda0       = %.4f m\n', lambda0);
fprintf('Max element separation D = %.4f m\n', D);
fprintf('Far-field distance z_ff  = %.4f m\n', z_ff);

%% ---------------- Observation Plane at z = z_ff ----------------
theta_max_deg = 40;                         % half-angle of plane to display
span = z_ff*tan(deg2rad(theta_max_deg));    % transverse half-width [m]

Npts = 301;
xv = linspace(-span, span, Npts);
yv = linspace(-span, span, Npts);
[Xo, Yo] = meshgrid(xv, yv);
Zo = z_ff*ones(size(Xo));

%% ---------------- Field Superposition (exact spherical waves) ----------------
% (Computed before the ring so the ring radius can be derived from the field.)
Efield = zeros(size(Xo));
for n = 1:Nelem
    Rn = sqrt((Xo-Xe(n)).^2 + (Yo-Ye(n)).^2 + (Zo-Ze(n)).^2);
    Efield = Efield + excitation(n) * exp(-1j*k0*Rn) ./ Rn;
end

Emag_dB = 20*log10(abs(Efield)/max(abs(Efield(:))));
Ephase  = angle(Efield);

%% ---------------- Integration Contour (ring chosen from field profile) ----------------
% Azimuthally averaged radial magnitude profile of |E| about the plane center
r_vec  = linspace(0, span, 500);
phi_t  = linspace(0, 2*pi, 180);
[Rg, PHg] = meshgrid(r_vec, phi_t);
Eabs   = abs(Efield);
Epolar = interp2(Xo, Yo, Eabs, Rg.*cos(PHg), Rg.*sin(PHg), 'linear');
prof   = mean(Epolar, 1);               % mean over azimuth -> radial profile
prof_n = prof / max(prof);              % normalized to peak

switch ring_method
    case 'peak'
        % First local maximum after the central null = crest of the donut
        idx = find(islocalmax(prof_n, 'MinProminence', ring_min_prominence), 1, 'first');
        if isempty(idx), [~, idx] = max(prof_n); end
    case 'threshold'
        % First radius where magnitude rises above threshold
        thresh_lin = 10^(ring_thresh_dB/20);
        idx = find(prof_n >= thresh_lin, 1, 'first');
        if isempty(idx), [~, idx] = max(prof_n); end
    otherwise
        error('ring_method must be ''peak'' or ''threshold''.');
end
r_ring = r_vec(idx);

phi_ring = linspace(0, 2*pi, 361);
xr = r_ring*cos(phi_ring);
yr = r_ring*sin(phi_ring);

fprintf('Ring radius (%s) = %.4f m  (%.1f deg off-axis)\n', ring_method, r_ring, ...
        rad2deg(atan(r_ring/z_ff)));
if r_ring > 0.9*span
    warning('Ring radius is near the observation-plane edge; consider increasing theta_max_deg.');
end

% Radial profile check
figure('Name','Radial Magnitude Profile');
plot(r_vec, 20*log10(prof_n)); hold on;
xline(r_ring, 'r--', 'Ring radius'); grid on;
xlabel('r [m]'); ylabel('|E| [dB, normalized]');
title('Azimuth-averaged radial profile');
ylim([-40 3]);

%% ---------------- Plots ----------------
figure('Name','Array Geometry');
plot(Xe*1e3, Ye*1e3, 'o', 'MarkerFaceColor','b'); axis equal; grid on;
xlabel('x [mm]'); ylabel('y [mm]');
title(sprintf('%dx%d Array (dx=%.1f mm, dy=%.1f mm)', Nx, Ny, dx_m*1e3, dy_m*1e3));

figure('Name','Element Excitation Phase');
scatter(Xe*1e3, Ye*1e3, 120, rad2deg(elem_phase), 'filled');
axis equal; grid on; colormap(gca,'hsv'); c = colorbar; c.Label.String = 'Phase [deg]';
xlabel('x [mm]'); ylabel('y [mm]');
title_str = sprintf('Element Phase, OAM mode %s = %d', ellTeX, l_mode);
if phase_error
    title_str = [title_str sprintf(' (+phase error, RMS=%.1f deg)', phase_error_rms)];
end
title(title_str, 'Interpreter', 'latex');

if amplitude_error
    figure('Name','Element Excitation Amplitude');
    scatter(Xe*1e3, Ye*1e3, 120, 20*log10(elem_amp), 'filled');
    axis equal; grid on; colormap(gca,'parula'); c = colorbar; c.Label.String = 'Amplitude [dB]';
    xlabel('x [mm]'); ylabel('y [mm]');
    title(sprintf('Element Amplitude Error (RMS=%.1f dB)', amplitude_error_rms));
end

% ---- Combined magnitude and phase patterns ----
figure('Name','Magnitude and Phase Patterns at z_{ff}', ...
       'Position',[100 100 1200 550]);

% ---- Magnitude pattern ----
subplot(1,2,1);
imagesc(xv, yv, Emag_dB);
axis xy equal tight;
colormap(gca, parula);
c = colorbar;
c.Label.String = '|E| [dB, normalized]';
clim([-30 0]);

xlabel('x [m]');
ylabel('y [m]');
title(sprintf('Magnitude Pattern at $z_{ff}$ = %.3f m', z_ff), ...
    'Interpreter','latex');

hold on;
plot(xr, yr, 'w--', 'LineWidth', 2, ...
    'DisplayName', sprintf('Integration contour (r = %.2f m)', r_ring));
plot(xr(1), yr(1), 'wo', 'MarkerFaceColor', 'w', ...
    'DisplayName', '\phi = 0 (start of integral)');
hold off;
legend('Location','southoutside');

% ---- Phase pattern ----
subplot(1,2,2);
imagesc(xv, yv, rad2deg(Ephase));
axis xy equal tight;
colormap(gca, hsv);
c = colorbar;
c.Label.String = 'Phase [deg]';

xlabel('x [m]');
ylabel('y [m]');
title(sprintf('Phase Pattern at $z_{ff}$ = %.3f m', z_ff), ...
    'Interpreter','latex');

hold on;
plot(xr, yr, 'k--', 'LineWidth', 2, ...
    'DisplayName', sprintf('Integration contour (r = %.2f m)', r_ring));
plot(xr(1), yr(1), 'ko', 'MarkerFaceColor', 'k', ...
    'DisplayName', '\phi = 0 (start of integral)');
hold off;
legend('Location','southoutside');

sgtitle(sprintf('Structured Wave at $z_{ff}$ = %.3f m, %s = %d', ...
    z_ff, ellTeX, l_mode), 'Interpreter','latex');

%% ---------------- OAM Verification: Phase vs. Azimuth on a Ring ----------------
% Sample the field on the ring and confirm the phase ramps linearly with
% slope l_mode as azimuth goes 0->360 deg.
Ering = zeros(size(phi_ring));
for n = 1:Nelem
    Rn = sqrt((xr-Xe(n)).^2 + (yr-Ye(n)).^2 + z_ff^2);
    Ering = Ering + excitation(n) * exp(-1j*k0*Rn) ./ Rn;
end

figure('Name','Phase vs Azimuth on Ring');
plot(rad2deg(phi_ring), unwrap(angle(Ering))*180/pi, 'LineWidth', 1.5); grid on;
xlabel('Azimuth angle \phi [deg]'); ylabel('Unwrapped phase [deg]');
title(sprintf('Phase Ramp on Ring (r = %.2f m), slope should be %s = %d', r_ring, ellTeX, l_mode), ...
    'Interpreter', 'latex');

%% ---------------- OAM Mode Purity Decomposition ----------------
% Project the ring field onto each OAM basis mode exp(j*ell*phi) via
%   c_ell = (1/2pi) * integral_0^2pi E(phi) * exp(-j*ell*phi) dphi
% The modal power is |c_ell|^2; normalize across the ell-range so powers sum to 1.
l_range = -6:6;
c_l = zeros(size(l_range));
for k = 1:numel(l_range)
    l_k = l_range(k);
    integrand = Ering .* exp(-1j*l_k*phi_ring);
    c_l(k) = (1/(2*pi)) * trapz(phi_ring, integrand);   % phi_ring spans a full 0->2pi period
end

modal_power = abs(c_l).^2;
modal_power_norm = modal_power / sum(modal_power);      % normalize over the ell = -6..6 range

figure('Name','OAM Mode Purity');
bar(l_range, modal_power_norm, 'FaceColor', [0.2 0.4 0.8]);
grid on;
xlabel(['OAM mode index ' ellTeX], 'Interpreter', 'latex'); ylabel('Normalized modal power');
title(sprintf('Mode Purity Decomposition on Ring (r = %.2f m), designed %s = %d', r_ring, ellTeX, l_mode), ...
    'Interpreter', 'latex');
xticks(l_range);

[peak_power, peak_idx] = max(modal_power_norm);
fprintf('Mode purity: peak at l = %d with %.2f%% of power (designed l = %d)\n', ...
    l_range(peak_idx), 100*peak_power, l_mode);