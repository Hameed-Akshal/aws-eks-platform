output "node_group_name" {
  value = aws_eks_node_group.general.node_group_name
}

output "node_iam_role_arn" {
  value = aws_iam_role.nodes.arn
}

output "node_iam_role_name" {
  value = aws_iam_role.nodes.name
}
