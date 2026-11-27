import torch
from torchvision import datasets, transforms

sd = torch.load("python/model_fp32.pt")

w1 = sd["fc1.weight"]
s1 = w1.abs().max() / 127
w1_q = torch.round(w1 / s1).clamp(-127, 127).to(torch.int32)

test_ds = datasets.MNIST("data", train=False, download=True, transform=transforms.ToTensor())
x = test_ds.data.float().div(255).view(-1, 784)

sx = 1 / 127
x_q = torch.round(x / sx).to(torch.int32)

b1_q = torch.round(sd["fc1.bias"] / (s1 * sx)).to(torch.int32)

acc1 = x_q @ w1_q.T + b1_q

print("x_q range:", x_q.min().item(), "to", x_q.max().item())
print("acc1 dtype:", acc1.dtype)
print("acc1 actual max |value|:", acc1.abs().max().item())
print("worst-case |value| (ignoring bias):", 127 * 127 * 784)

float_l1 = x @ w1.T + sd["fc1.bias"]
back = acc1.float() * (s1 * sx)
print("mean |float layer 1|:", float_l1.abs().mean().item())
print("mean |difference|:", (back - float_l1).abs().mean().item())
