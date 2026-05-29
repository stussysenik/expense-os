SBCL := sbcl --noinform --non-interactive

.PHONY: run test

run:
	sbcl --noinform \
	  --eval '(require :asdf)' \
	  --eval '(push #p"./" asdf:*central-registry*)' \
	  --eval '(asdf:load-system :expense-kernel)' \
	  --eval '(expense-kernel/api:start-server :port 4100)'

test:
	$(SBCL) \
	  --eval '(require :asdf)' \
	  --eval '(push #p"./" asdf:*central-registry*)' \
	  --eval '(asdf:load-system :expense-kernel/test)' \
	  --eval '(fiveam:run! :expense-kernel)' \
	  --eval '(sb-ext:exit)'
