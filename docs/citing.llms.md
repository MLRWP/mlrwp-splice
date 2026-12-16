# Citing and credits

## SPLICE and SynthETIC

The data sets are simulated by **SPLICE**, which is built on **SynthETIC**. The ideas, the models and the software are theirs. Please cite both papers whenever you use the data.

- Avanzi B, Taylor G, Wang M (2023). “SPLICE: A synthetic paid loss and incurred cost experience simulator.” *Annals of Actuarial Science*, *17*(1), 7-35. doi:10.1017/S1748499522000057 <https://doi.org/10.1017/S1748499522000057>.
- Avanzi B, Taylor G, Wang M, Wong B (2021). “SynthETIC: An individual insurance claim simulator with feature control.” *Insurance: Mathematics and Economics*, *100*, 296-308. doi:10.1016/j.insmatheco.2021.06.004 <https://doi.org/10.1016/j.insmatheco.2021.06.004>.

The packages’ authors:

- **SPLICE**: Benjamin Avanzi, Greg Taylor, Melantha Wang and William Ho.
- **SynthETIC**: Benjamin Avanzi, William Ho, Greg Taylor, Melantha Wang and Bernard Wong, with Patrick Laub.

Both are on CRAN ([SPLICE](https://CRAN.R-project.org/package=SPLICE), [SynthETIC](https://CRAN.R-project.org/package=SynthETIC)) and the papers are open on arXiv ([SPLICE](https://arxiv.org/abs/2109.04058), [SynthETIC](https://arxiv.org/abs/2008.05693)). In BibTeX:

    @Article{splice,
      title = {{SPLICE}: {A} synthetic paid loss and incurred cost experience simulator},
      volume = {17},
      number = {1},
      doi = {10.1017/S1748499522000057},
      language = {en},
      journal = {Annals of Actuarial Science},
      publisher = {Cambridge University Press},
      author = {Benjamin Avanzi and Greg Taylor and Melantha Wang},
      month = {mar},
      year = {2023},
      pages = {7--35},
    }

    @Article{synthetic,
      title = {{SynthETIC}: {An} individual insurance claim simulator with feature control},
      volume = {100},
      doi = {10.1016/j.insmatheco.2021.06.004},
      language = {en},
      journal = {Insurance: Mathematics and Economics},
      author = {Benjamin Avanzi and Greg Taylor and Melantha Wang and Bernard Wong},
      month = {sep},
      year = {2021},
      pages = {296--308},
    }

## This repository

Please also cite the data sets themselves, with the release you used:

> McGuire, G. (2026). *mlrwp-splice: SPLICE claims data sets for reserving research*, release v0.1. Machine Learning in Reserving Working Party. <https://github.com/MLRWP/mlrwp-splice>

The repository’s `CITATION.cff` has the same in a machine-readable form.

The data and this site’s text are under CC BY 4.0, and the code under GPL-3, as SPLICE and SynthETIC are.

## Credits

Built for the [Machine Learning in Reserving Working Party](https://institute-and-faculty-of-actuaries.github.io/mlr-blog/), whose blog this site’s look comes from. The code that makes the data follows SPLICE’s own `generate_data()`.

Written by Grainne McGuire. Built with the assistance of Claude Code (Anthropic) running Claude Opus 5.5.
