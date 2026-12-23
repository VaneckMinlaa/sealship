# IND-faux-refus : Dix déploiements d'images conformes

| Rubrique | Valeur |
| --- | --- |
| Exigences | Indicateur section 10 |
| Date | 2026-12-23 18:28 UTC |
| Commit du dépôt | `60527b1` |
| Script | `recette/indicateur-faux-refus.sh` |

5 version(s) livrée(s) distincte(s) ; elles sont réutilisées à tour de rôle pour dix déploiements.

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-1 --image=ghcr.io/vaneckminlaa/sealship@sha256:1a94c2471837cc35315aa6760da8c2de5af68469e39544f84aeedf395badb9e4 --restart=Never
pod/ind-legitime-1 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-2 --image=ghcr.io/vaneckminlaa/sealship@sha256:2dbf855327ef5a263297a8873812423580c27a8061d507a45745295c98ef1758 --restart=Never
pod/ind-legitime-2 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-3 --image=ghcr.io/vaneckminlaa/sealship@sha256:6ce0c75f424d9f2b21eab87fa4def0a9c8e6d862e7cbc2ac16c12f5baec4fd4e --restart=Never
pod/ind-legitime-3 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-4 --image=ghcr.io/vaneckminlaa/sealship@sha256:a647eef1ba75a2f5e679894b626f675a477bf4ac8def7c880f498b84bac1d813 --restart=Never
pod/ind-legitime-4 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-5 --image=ghcr.io/vaneckminlaa/sealship@sha256:edfa3eec25f3d1ad4619c77b1bf47d1b3f111b47cdc1d3cdf917a0872eed6239 --restart=Never
pod/ind-legitime-5 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-6 --image=ghcr.io/vaneckminlaa/sealship@sha256:1a94c2471837cc35315aa6760da8c2de5af68469e39544f84aeedf395badb9e4 --restart=Never
pod/ind-legitime-6 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-7 --image=ghcr.io/vaneckminlaa/sealship@sha256:2dbf855327ef5a263297a8873812423580c27a8061d507a45745295c98ef1758 --restart=Never
pod/ind-legitime-7 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-8 --image=ghcr.io/vaneckminlaa/sealship@sha256:6ce0c75f424d9f2b21eab87fa4def0a9c8e6d862e7cbc2ac16c12f5baec4fd4e --restart=Never
pod/ind-legitime-8 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-9 --image=ghcr.io/vaneckminlaa/sealship@sha256:a647eef1ba75a2f5e679894b626f675a477bf4ac8def7c880f498b84bac1d813 --restart=Never
pod/ind-legitime-9 created
[code de sortie : 0]
```

```console
$ kubectl --context k3d-sealship -n attaque run ind-legitime-10 --image=ghcr.io/vaneckminlaa/sealship@sha256:edfa3eec25f3d1ad4619c77b1bf47d1b3f111b47cdc1d3cdf917a0872eed6239 --restart=Never
pod/ind-legitime-10 created
[code de sortie : 0]
```

Refus à tort : 0 sur 10.

- [x] Aucune image légitime refusée

**Résultat : RÉUSSI**
