.section .text
.global load
.type load, @function

load:
	add	a4, a0, zero	# a4 = 0 (running sum)
	add	a2, a0, a1	# a2 = upper limit (count + 1)
	add	a3, a0, zero	# a3 = 0 (loop counter)
loop:	add	a4, a3, a4	# sum += counter
	addi	a3, a3, 1	# counter++
	blt	a3, a2, loop	# if counter < limit, repeat
	add	a0, a4, zero	# return value in a0
	ret
