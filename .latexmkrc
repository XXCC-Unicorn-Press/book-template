## Choose TeX engine for PDF generation
$pdf_mode = 1; # pdflatex
# $pdf_mode = 5; # xelatex

## Change default `biber` call to help catch errors faster/clearer.
$biber = "biber --validate-datamodel %O %S";

## Show used CPU time.
$show_time = 1;

## Extra extensions of files to remove in a clean-up (`latexmk -c`)
$clean_ext = 'synctex.gz synctex.gz(busy)';
## Delete .bbl file in a clean-up if the bibliography file exists
$bibtex_use = 1.5;

## Keep exported PDFs from Inkscape SVGs when cleaning with `latexmk -C`
$cleanup_includes_cusdep_generated = 0;

## Write all auxiliary files in a separate directory
$aux_dir = '.aux';

## Match source directory structure inside $aux_dir for \include files
print `find . -maxdepth 2 -type f -name "*.tex" |
    sed -nE 's|\\./(.*)/.*|\\1|p' | sort -u |
    xargs -I {} mkdir -pv "$aux_dir"/{}`;
mkdir "$aux_dir" unless -d "$aux_dir";
mkdir "$aux_dir/memoize" unless -d "$aux_dir/memoize";

## Add figure directories to TEXINPUTS
ensure_path('TEXINPUTS', './figures/', './figures/inkscape/');

## Automatically export Inkscape .svg files to vector .pdf when missing or updated
add_cus_dep('svg', 'pdf', 0, 'svg2pdf');
sub svg2pdf {
    my $base = $_[0];
    if (!-f "$base.svg" && -f "figures/inkscape/$base.svg") {
        $base = "figures/inkscape/$base";
    }
    return system(
        'inkscape',
        "$base.svg",
        '--export-type=pdf',
        "--export-filename=$base.pdf"
    );
}

## Trigger one rerun when memoize records new externs, and ignore .mmz.log as a source dep
push @generated_exts, 'mmz', 'mmz.log';
add_hook('after_xlatex_analysis', \&mmz_analyze);
sub mmz_analyze {
    my $mmz_file = "$aux_dir1$$Pbase.mmz";
    return 0 unless -e $mmz_file && test_gen_file_time($mmz_file);
    rdb_remove_files($rule, "$mmz_file.log");
    open(my $fh, '<', $mmz_file) or return 0;
    while (<$fh>) {
        if (/^\\mmzNewExtern\s*\{/) {
            $$Pout_of_date = 1;
            last;
        }
    }
    close $fh;
    return 0;
}

## Use precompiled preamble (.aux/preamble.fmt) for pdfLaTeX, building or rebuilding if missing/stale
my $fmt_file = "$aux_dir/preamble.fmt";
my $is_non_build = grep { /^-(?:c|C|CA|clean|version|v|help|h)$/ } @ARGV;
if ($pdf_mode == 1 && !$is_non_build) {
    my $needs_rebuild = !-f $fmt_file ? 1 : 0;
    if (!$needs_rebuild) {
        my $fmt_mtime = (stat($fmt_file))[9] // 0;
        for my $dep (glob('preamble/*.tex'), 'precompile.sh') {
            next unless -f $dep;
            my $dep_mtime = (stat($dep))[9] // 0;
            if ($dep_mtime > $fmt_mtime) {
                $needs_rebuild = 1;
                last;
            }
        }
    }
    if ($needs_rebuild) {
        print "Latexmk: Building precompiled preamble ($fmt_file)...\n";
        system('./precompile.sh') == 0
            or die "Failed to build precompiled preamble ($fmt_file)\n";
    }
    ensure_path('TEXFORMATS', "./$aux_dir/");
    set_tex_cmds("--shell-escape --file-line-error -interaction=nonstopmode -fmt=preamble %O %S");
} else {
    set_tex_cmds("--shell-escape --file-line-error -interaction=nonstopmode %O %S");
}