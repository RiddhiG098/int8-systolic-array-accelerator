import torch
from torchvision import datasets, transforms

sd = torch.load("python/model_fp32.pt")

def quantize(w):
    scale = w.abs().max() / 127
    q = torch.round(w / scale).clamp(-127, 127).to(torch.int8)
    return q, scale

w1_q, s1 = quantize(sd["fc1.weight"])
w2_q, s2 = quantize(sd["fc2.weight"])

print("fc1 shape:", tuple(w1_q.shape), "scale:", s1.item())
print("fc1 int8 range:", w1_q.min().item(), "to", w1_q.max().item())
print("fc2 shape:", tuple(w2_q.shape), "scale:", s2.item())
print("fc2 int8 range:", w2_q.min().item(), "to", w2_q.max().item())

w1_dq = w1_q.float() * s1
w2_dq = w2_q.float() * s2
err = (sd["fc1.weight"] - w1_dq).abs().mean().item()
print("fc1 mean absolute error:", err)

test_ds = datasets.MNIST("data", train=False, download=True, transform=transforms.ToTensor())
x = test_ds.data.float().div(255).view(-1, 784)
y = test_ds.targets

h = torch.relu(x @ w1_dq.T + sd["fc1.bias"])
out = h @ w2_dq.T + sd["fc2.bias"]
acc = (out.argmax(1) == y).float().mean().item() * 100
print(f"accuracy with INT8 weights: {acc:.2f}%")
