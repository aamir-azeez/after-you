gen='link_routes/|tests/fixtures/|link_pipes.json|protocol-journey.ts|protocol-cooperative.ts|backend/src/v2/.*.json'
for b in "$@"; do
 n=${b%%:*}; sha=${b##*:}
 if git merge-base --is-ancestor $sha HEAD; then echo "IN $n"; continue; fi
 if git merge --no-ff -m "Merge $n" $sha >/dev/null 2>&1; then echo "OK $n"; continue; fi
 for f in $(git diff --name-only --diff-filter=U | grep -E "$gen"); do git checkout --ours -- "$f" && git add "$f"; done
 rest=$(git diff --name-only --diff-filter=U)
 if [ -z "$rest" ]; then git commit -q -m "Merge $n" && echo "OK(gen) $n"; else echo "CONFLICT $n"; echo "$rest"; break; fi
done
