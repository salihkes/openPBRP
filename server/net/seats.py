"""How many sockets each address holds, so that none holds too many."""

from collections import Counter


class Seats:
    def __init__(self, per_ip):
        self.per_ip = per_ip
        self.taken = Counter()

    def take(self, ip):
        if self.taken[ip] >= self.per_ip:
            return False
        self.taken[ip] += 1
        return True

    def free(self, ip):
        self.taken[ip] -= 1
        if self.taken[ip] <= 0:
            del self.taken[ip]
